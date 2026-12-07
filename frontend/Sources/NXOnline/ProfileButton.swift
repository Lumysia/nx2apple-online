import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct ProfilePicture: View {
    let image: NSImage?
    let animal: String
    let color: String
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: color) ?? DS.Color.textTertiary.opacity(0.35))
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Text(AvatarAnimals.emoji(animal) ?? "🙂").font(.system(size: size * 0.56))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(DS.Color.separator))
        .accessibilityHidden(true)
    }
}

@MainActor
enum ProfilePictures {
    private static var cache: [URL: (date: Date, image: NSImage)] = [:]

    static func image(_ url: URL?) -> NSImage? {
        guard let url else { return nil }
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        if let hit = cache[url], hit.date == date { return hit.image }
        guard let image = NSImage(contentsOf: url) else { return nil }
        cache[url] = (date, image)
        return image
    }
}

extension OnlineProfiles {
    func picture(of id: String, size: CGFloat) -> ProfilePicture {
        ProfilePicture(image: ProfilePictures.image(picture(id)), animal: animal(id), color: color(id), size: size)
    }
}

package struct ProfileButton: View {
    package enum Place { case header, console }

    private let place: Place
    private let store: PlayerProfileStore?
    private let localizer: Localizer?
    @ObservedObject private var sync: ProfileSync
    @ObservedObject private var profiles: OnlineProfiles
    @ObservedObject private var p2p: P2PFriends
    @EnvironmentObject private var pad: PadFocus

    package init(_ place: Place, players: PlayerProfileStore? = nil, localizer: Localizer? = nil, sync: ProfileSync = .shared) {
        self.place = place
        store = players
        self.localizer = localizer
        _sync = ObservedObject(wrappedValue: sync)
        _profiles = ObservedObject(wrappedValue: sync.profiles)
        _p2p = ObservedObject(wrappedValue: .shared)
    }

    package static let headerID = "top.player"
    package static let consoleID = "console.chip.profile"
    private var id: String { place == .header ? Self.headerID : Self.consoleID }
    private var scope: String { place == .header ? "main" : "console" }
    private var connected: Bool { profiles.currentIsOnline && p2p.phase == .ready }

    package var body: some View {
        if let players = store ?? sync.players, let loc = localizer ?? sync.localizer {
            let name = players.displayName(players.active)
            Button { sync.openSwitcher() } label: { face(players.activeID) }
                .buttonStyle(.plain)
                .launcherHover()
                .help(String(format: loc.t("profiles.button"), name))
                .accessibilityLabel(String(format: loc.t("profiles.button"), name))
                .accessibilityValue(loc.t(connected ? "profiles.online" : profiles.currentIsOnline ? "profiles.connecting" : "profiles.local"))
                .padTarget(id, scope: scope) { sync.openSwitcher() }
                .environment(\.padRingStyle, place == .console ? PadRingStyle.none : PadRingStyle.hug)
                .task { await p2p.open() }
                .sheet(isPresented: $sync.switcherOpen, onDismiss: { pad.scope = scope; sync.page = .pick }) {
                    ProfileSheet(sync: sync, players: players)
                        .environmentObject(loc)
                        .environmentObject(pad)
                }
        }
    }

    @ViewBuilder private func face(_ active: String) -> some View {
        let focused = pad.visible && pad.focused == id
        switch place {
        case .header:
            profiles.picture(of: active, size: LauncherControl.height - 6)
                .padding(3)
                .launcherGlass(in: Circle())
                .overlay(alignment: .bottomTrailing) { dot(10) }
                .contentShape(Circle())
        case .console:
            profiles.picture(of: active, size: DS.Console.Control.topBar - 8)
                .padding(4)
                .launcherControlSurface(in: Circle())
                .overlay { if focused { Circle().strokeBorder(DS.Color.accent, lineWidth: DS.Console.Control.focusRing) } }
                .launcherGlassLayer()
                .overlay(alignment: .bottomTrailing) { dot(14) }
                .contentShape(Circle())
        }
    }

    @ViewBuilder private func dot(_ size: CGFloat) -> some View {
        if connected {
            Circle().fill(DS.Color.statusSuccess).frame(width: size, height: size)
                .overlay(Circle().strokeBorder(DS.Color.background, lineWidth: 2))
                .accessibilityHidden(true)
        }
    }
}

struct OfflineProfileCard: View {
    @ObservedObject private var profiles = OnlineProfiles.shared
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        CardGroup("") {
            HStack(spacing: DS.Space.m) {
                profiles.picture(of: profiles.current, size: 48)
                VStack(alignment: .leading, spacing: DS.Space.xxs) {
                    Text(loc.t("profiles.offline.title")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary)
                    Text(loc.t("profiles.offline.note")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: DS.Space.s)
                Button(action: goOnline) {
                    Text(loc.t("profiles.goOnline")).font(DS.Font.bodyStrong).padding(.horizontal, 18).frame(height: LauncherControl.height)
                }
                .buttonStyle(LauncherActionButtonStyle())
                .padTarget("friends.goOnline", scope: "main", activate: goOnline)
            }
            .padding(DS.Space.m)
        }
    }

    private func goOnline() {
        let id = profiles.current
        Task { await profiles.goOnline(id) }
    }
}
