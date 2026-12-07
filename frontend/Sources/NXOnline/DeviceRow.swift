import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct DeviceRow: View {
    @ObservedObject var p2p: P2PFriends
    let device: OnlineDevice
    let detail: String
    @EnvironmentObject private var loc: Localizer
    @State private var renaming = false
    @State private var removing = false
    @State private var coloring = false
    @State private var newName = ""

    private var id: String { "friends.devices." + device.device }
    private var canRemove: Bool { p2p.keeper && !device.this }

    var body: some View {
        HStack(spacing: DS.Space.s) {
            Button { coloring = true } label: { DeviceRingPreview(ring: device.color) }
                .buttonStyle(.plain).launcherHover()
                .help(loc.t("friends.devices.ring"))
                .accessibilityLabel(String(format: loc.t("friends.devices.ringFor"), device.label))
                .padTarget(id + ".ring", scope: "main") { coloring = true }
                .popover(isPresented: $coloring, arrowEdge: .bottom) {
                    RingPalette(current: device.color) { color in
                        coloring = false
                        Task { await p2p.setRing(device, color: color) }
                    }
                    .environmentObject(loc)
                }
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                if renaming {
                    OnlineField(placeholder: device.label, text: $newName, label: loc.t("friends.devices.rename"), onSubmit: rename)
                        .frame(maxWidth: 240)
                        .onExitCommand { renaming = false }
                } else {
                    Button(action: startRename) {
                        Text(device.label).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                    }
                    .buttonStyle(.plain).launcherHover(enabled: p2p.canRename(device))
                    .disabled(!p2p.canRename(device))
                    .help(loc.t("friends.devices.rename"))
                    .padTarget(id + ".name", scope: "main", enabled: p2p.canRename(device), activate: startRename)
                }
                if !detail.isEmpty {
                    Text(detail).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: DS.Space.s)
            if renaming {
                Button(loc.t("friends.link.cancel")) { renaming = false }
                Button(loc.t("friends.devices.renameSave"), action: rename)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || p2p.busy)
                    .padTarget(id + ".save", scope: "main", activate: rename)
            } else if removing {
                Button(loc.t("friends.link.cancel")) { removing = false }
                    .padTarget(id + ".keep", scope: "main") { removing = false }
                Button(loc.t("friends.devices.remove")) { removing = false; Task { await p2p.removeDevice(device.device) } }
                    .buttonStyle(DSDestructiveButtonStyle())
                    .padTarget(id + ".remove", scope: "main") { removing = false; Task { await p2p.removeDevice(device.device) } }
            } else {
                Menu {
                    if p2p.canRename(device) { Button(loc.t("friends.devices.rename"), action: startRename) }
                    Button(loc.t("friends.devices.ring")) { coloring = true }
                    if canRemove {
                        Divider()
                        Button(loc.t("friends.devices.remove"), role: .destructive) { removing = true }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help(loc.t("friends.devices.more")).accessibilityLabel(String(format: loc.t("friends.devices.moreFor"), device.label))
                .padTarget(id + ".more", scope: "main") { if canRemove { removing = true } else { coloring = true } }
            }
        }
        .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
    }

    private func startRename() {
        guard p2p.canRename(device) else { return }
        newName = device.label
        removing = false
        renaming = true
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        renaming = false
        guard name != device.label else { return }
        Task { await p2p.renameDevice(device.device, label: name) }
    }
}

struct DeviceRingPreview: View {
    let ring: String?
    var size: CGFloat = 40
    @ObservedObject private var profiles = OnlineProfiles.shared
    @State private var image: NSImage?

    private var key: String {
        let id = profiles.current
        let stamp = profiles.picture(id).flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        return [ring ?? "", id, profiles.animal(id), profiles.color(id), stamp.map { String($0.timeIntervalSince1970) } ?? ""].joined(separator: "|")
    }

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: ring) ?? DS.Color.surfaceRaised)
            if let image { Image(nsImage: image).resizable().interpolation(.high).scaledToFit() }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: key) {
            let id = profiles.current
            image = RoomProfile.jpeg(picture: profiles.picture(id), animal: profiles.animal(id), color: profiles.color(id), ring: ring)
                .flatMap { NSImage(data: $0) }
        }
    }
}

struct RingPalette: View {
    let current: String?
    let pick: (String) -> Void
    @EnvironmentObject private var loc: Localizer

    private let columns = Array(repeating: GridItem(.fixed(28), spacing: DS.Space.s), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(loc.t("friends.devices.ring")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary)
            LazyVGrid(columns: columns, spacing: DS.Space.s) {
                ForEach(AvatarAnimals.rings, id: \.self) { color in
                    let chosen = current?.uppercased() == color.uppercased()
                    Button { pick(color) } label: {
                        Circle().fill(Color(profileHex: color) ?? .gray).frame(width: 24, height: 24)
                            .padding(2)
                            .overlay(Circle().strokeBorder(chosen ? DS.Color.textPrimary : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain).launcherHover()
                    .accessibilityLabel(color).accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            Text(loc.t("friends.devices.ringNote")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DS.Space.m)
        .frame(width: 4 * 28 + 3 * DS.Space.s + 2 * DS.Space.m)
    }
}
