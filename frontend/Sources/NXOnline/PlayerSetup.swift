import SwiftUI
import AppKit
import CoreImage.CIFilterBuiltins
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct PlayerSetupCard: View {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var name = ""
    @State private var having = false
    @State private var deviceName = P2PFriends.defaultDeviceName
    @State private var phrase = ""

    var body: some View {
        CardGroup(loc.t("friends.setup.title"), footnote: footnote) {
            VStack(alignment: .leading, spacing: 0) {
                switch p2p.phase {
                case .closed, .opening:
                    HStack(spacing: DS.Space.s) {
                        ProgressView().controlSize(.small)
                        Text(loc.t("friends.setup.opening")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    }
                    .padded()
                case .failed(let reason):
                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        DSRowMessageView(.warning(String(format: loc.t("friends.setup.failed"), reason)))
                        Button(loc.t("friends.setup.retry")) { Task { await p2p.open() } }
                            .padTarget("friends.setup.retry", scope: "main") { Task { await p2p.open() } }
                    }
                    .padded()
                case .removed:
                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        DSRowMessageView(.warning(loc.t("friends.removed")))
                        Button(loc.t("nextendo.friends.forget")) { Task { await p2p.forget() } }
                            .padTarget("friends.setup.forget", scope: "main") { Task { await p2p.forget() } }
                    }
                    .padded()
                case .needsSetup, .ready:
                    if let linking = p2p.linking {
                        LinkingPanel(p2p: p2p, linking: linking).padded()
                    } else if having {
                        haveOne.padded()
                    } else {
                        start
                    }
                }
                if let notice = p2p.notice, case .friends(let reason) = notice {
                    DSRowMessageView(.warning(reason)).padding(.horizontal, DS.Space.m).padding(.bottom, DS.Space.m)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
        .onAppear(perform: suggestName)
    }

    private func suggestName() {
        let profiles = OnlineProfiles.shared
        guard name.isEmpty, profiles.current != OnlineProfiles.defaultID else { return }
        name = profiles.known.first { $0.id == profiles.current }?.name ?? ""
    }

    private var footnote: String { p2p.phase == .needsSetup && !having && p2p.linking == nil ? loc.t("friends.setup.note") : "" }

    private var start: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DS.Space.s) {
                OnlineField(placeholder: loc.t("friends.setup.namePlaceholder"), text: $name, label: loc.t("nextendo.friends.name"), onSubmit: create)
                Button(action: create) {
                    Text(loc.t("friends.setup.create")).font(DS.Font.bodyStrong).padding(.horizontal, 18).frame(height: LauncherControl.height)
                }
                .buttonStyle(LauncherActionButtonStyle())
                .disabled(p2p.busy)
                .padTarget("friends.setup.create", scope: "main", activate: create)
                .launcherRowControls()
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
            CardDivider()
            CardRow(loc.t("friends.setup.haveTitle"), detail: loc.t("friends.setup.haveDetail")) {
                Button(loc.t("friends.setup.have")) { having = true }
                    .padTarget("friends.setup.have", scope: "main") { having = true }
            }
        }
    }

    private var haveOne: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text(loc.t("friends.setup.linkNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            OnlineField(placeholder: P2PFriends.defaultDeviceName, text: $deviceName, label: loc.t("friends.setup.deviceName"), onSubmit: link)
                .frame(maxWidth: 260)
            Button(loc.t("friends.setup.link"), action: link)
                .disabled(p2p.busy)
                .padTarget("friends.setup.link", scope: "main", activate: link)
            CardDivider()
            Text(loc.t("friends.setup.recoverNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            OnlineTextArea(text: $phrase, label: loc.t("friends.setup.recover"))
            HStack(spacing: DS.Space.s) {
                Button(loc.t("friends.link.cancel")) { having = false }
                Spacer(minLength: DS.Space.s)
                Button(loc.t("friends.setup.recover")) { Task { await p2p.recover(phrase: phrase) } }
                    .disabled(p2p.busy || phrase.split(whereSeparator: \.isWhitespace).count != 24)
                    .padTarget("friends.setup.recover", scope: "main") { Task { await p2p.recover(phrase: phrase) } }
            }
        }
    }

    private func create() {
        Task {
            await p2p.create(name: name)
            await ProfileSync.shared.shareCurrentPicture()
        }
    }
    private func link() { Task { await p2p.linkThisDevice(name: deviceName) } }
}

struct LinkingPanel: View {
    @ObservedObject var p2p: P2PFriends
    let linking: P2PFriends.Linking
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            if !linking.link.isEmpty {
                HStack(alignment: .top, spacing: DS.Space.l) {
                    if let qr = QRImage.make(linking.link) {
                        Image(nsImage: qr).interpolation(.none).resizable().frame(width: 132, height: 132)
                            .padding(DS.Space.xs).background(.white, in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityLabel(loc.t("friends.link.qr"))
                    }
                    VStack(alignment: .leading, spacing: DS.Space.xs) {
                        Text(loc.t("friends.link.code")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        Text(linking.code).font(.system(size: 28, weight: .semibold, design: .monospaced)).textSelection(.enabled)
                        Text(loc.t("friends.link.codeNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if linking.words.isEmpty {
                HStack(spacing: DS.Space.s) {
                    ProgressView().controlSize(.small)
                    Text(loc.t("friends.link.waiting")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    Spacer(minLength: DS.Space.s)
                    Button(loc.t("friends.link.cancel")) { p2p.cancelLink() }
                }
            } else {
                Text(loc.t("friends.link.words")).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                HStack(spacing: DS.Space.s) {
                    ForEach(linking.words, id: \.self) { word in
                        Text(word).font(.system(size: 18, weight: .semibold, design: .rounded))
                            .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
                            .background(DS.Color.surface, in: Capsule())
                    }
                }
                if linking.confirmed {
                    HStack(spacing: DS.Space.s) {
                        ProgressView().controlSize(.small)
                        Text(loc.t("friends.link.confirming")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    }
                } else {
                    DSSheetConfirmButtons(cancelTitle: loc.t("friends.link.different"), confirmTitle: loc.t("friends.link.same"),
                                          scope: "friends.link", cancel: { p2p.answerLink(false) }, confirm: { p2p.answerLink(true) })
                }
            }
        }
    }
}

struct RecoveryPhraseCard: View {
    @ObservedObject var p2p: P2PFriends
    let phrase: String
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        CardGroup(loc.t("friends.phrase.title"), footnote: loc.t("friends.phrase.note")) {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                let words = phrase.split(separator: " ").map(String.init)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 4), alignment: .leading, spacing: DS.Space.xs) {
                    ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                        HStack(spacing: DS.Space.xs) {
                            Text("\(index + 1)").font(DS.Font.callout).monospacedDigit().foregroundStyle(DS.Color.textTertiary).frame(width: 22, alignment: .trailing)
                            Text(word).font(.system(size: 14, weight: .medium, design: .monospaced))
                        }
                    }
                }
                .textSelection(.enabled)
                HStack {
                    CopyButton(id: "friends.phrase.copy", title: loc.t("friends.phrase.copy"), copiedTitle: loc.t("nextendo.friends.copied")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(phrase, forType: .string)
                        CopyFeedback.shared.flash("friends.phrase.copy")
                    }
                    Spacer(minLength: DS.Space.s)
                    Button(loc.t("friends.phrase.done")) { p2p.dismissRecoveryPhrase() }
                        .padTarget("friends.phrase.done", scope: "main") { p2p.dismissRecoveryPhrase() }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.m)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }
}

struct ThisDeviceCard: View {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var adding = false
    @State private var forgetting = false
    @State private var removing: String?
    @State private var renaming: String?
    @State private var newName = ""

    var body: some View {
        CardGroup(loc.t("nextendo.friends.identity"), footnote: loc.t("nextendo.friends.relayNote")) {
            if p2p.keeper {
                HStack(spacing: DS.Space.s) {
                    Text(loc.t("friends.devices.addHint")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: DS.Space.s)
                    Button { adding = true } label: { Label(loc.t("friends.devices.addTitle"), systemImage: "plus") }
                        .disabled(p2p.busy || p2p.linking != nil)
                        .padTarget("friends.devices.add", scope: "main") { adding = true }
                }
                .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
                CardDivider()
            }
            ForEach(Array(p2p.devices.enumerated()), id: \.element.device) { index, device in
                if index > 0 { CardDivider() }
                if renaming == device.device {
                    HStack(spacing: DS.Space.s) {
                        OnlineField(placeholder: device.label, text: $newName, label: loc.t("friends.devices.rename"), onSubmit: { rename(device) })
                        Button(loc.t("friends.link.cancel")) { renaming = nil }
                        Button(loc.t("friends.devices.renameSave")) { rename(device) }
                            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty || p2p.busy)
                    }
                    .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
                } else {
                    CardRow(device.label, detail: detail(device)) {
                        if p2p.canRename(device) {
                            Button(loc.t("friends.devices.rename")) { newName = device.label; renaming = device.device }
                        }
                        if p2p.keeper, !device.this {
                            if removing == device.device {
                                Button(loc.t("friends.link.cancel")) { removing = nil }
                                Button(loc.t("friends.devices.remove")) { removing = nil; Task { await p2p.removeDevice(device.device) } }
                            } else {
                                Button(loc.t("friends.devices.remove")) { removing = device.device }
                            }
                        }
                    }
                }
            }
            if !p2p.keeper {
                CardDivider()
                CardRow(loc.t("friends.devices.keeperOnly")) { EmptyView() }
            }
            CardDivider()
            VStack(alignment: .leading, spacing: DS.Space.s) {
                if forgetting {
                    DSRowMessageView(.warning(loc.t("nextendo.friends.forgetAsk")))
                    DSSheetConfirmButtons(cancelTitle: loc.t("nextendo.friends.cancel"), confirmTitle: loc.t("nextendo.friends.forget"),
                                          role: .destructive, scope: "friends.forget", cancel: { forgetting = false },
                                          confirm: { forgetting = false; Task { await p2p.forget() } })
                } else {
                    HStack {
                        Spacer(minLength: DS.Space.s)
                        Button(loc.t("nextendo.friends.forget")) { forgetting = true }
                            .padTarget("friends.forget", scope: "main") { forgetting = true }
                    }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
        .sheet(isPresented: $adding) { AddDeviceSheet(p2p: p2p) { adding = false }.environmentObject(loc) }
    }

    private func rename(_ device: OnlineDevice) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        renaming = nil
        Task { await p2p.renameDevice(device.device, label: name) }
    }

    private func detail(_ device: OnlineDevice) -> String {
        var parts: [String] = []
        if device.this { parts.append(loc.t("friends.devices.this")) }
        if device.keeper { parts.append(loc.t("friends.devices.keeper")) }
        let locale = Locale(identifier: loc.lang.locales.first ?? loc.lang.code)
        if !device.this {
            switch P2PFriends.seen(device) {
            case .now: parts.append(loc.t("friends.devices.online"))
            case .at(let date):
                parts.append(String(format: loc.t("friends.devices.lastSeen"),
                                    date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale))))
            case .never: parts.append(loc.t("friends.devices.neverSeen"))
            }
        }
        return parts.joined(separator: " · ")
    }

}

enum QRImage {
    static func make(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: output)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
}

private extension View {
    func padded() -> some View { padding(DS.Space.m) }
}

/// The sheet behind "Add a device": what to do on the other device, its code, and (secondary) whether it becomes the keeper.
/// The link's words and the wait for the other side show here too, then that it worked.
struct AddDeviceSheet: View {
    @ObservedObject var p2p: P2PFriends
    let close: () -> Void
    @EnvironmentObject private var loc: Localizer
    @State private var code = ""
    @State private var asKeeper = false
    @State private var started = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text(loc.t("friends.devices.addTitle")).font(DS.Font.headline)
            if let linking = p2p.linking {
                LinkingPanel(p2p: p2p, linking: linking)
            } else if started && p2p.justLinked {
                DSRowMessageView(.success(loc.t("friends.devices.linked")))
                HStack { Spacer(); Button(loc.t("friends.phrase.done"), action: finish).keyboardShortcut(.defaultAction) }
            } else {
                Text(loc.t("friends.devices.addSteps")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                OnlineField(placeholder: "XXXX-XXXX", text: $code, label: loc.t("friends.link.code"), monospaced: true, onSubmit: add)
                    .frame(maxWidth: 220)
                Toggle(loc.t("friends.devices.asKeeper"), isOn: $asKeeper).toggleStyle(.checkbox)
                    .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                if let notice = p2p.notice, started, case .friends(let reason) = notice {
                    DSRowMessageView(.warning(reason))
                }
                HStack(spacing: DS.Space.s) {
                    Spacer()
                    Button(loc.t("friends.link.cancel"), action: finish)
                    Button(loc.t("friends.devices.add"), action: add)
                        .keyboardShortcut(.defaultAction)
                        .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty || p2p.busy)
                }
            }
        }
        .padding(DS.Space.l)
        .frame(width: 420)
        .buttonStyle(LauncherSecondaryButtonStyle())
        .onAppear { p2p.justLinked = false }
    }

    private func add() {
        let typed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        started = true
        p2p.justLinked = false
        Task { await p2p.addDevice(code: typed, asKeeper: asKeeper) }
    }

    private func finish() {
        if p2p.linking != nil { p2p.cancelLink() }
        p2p.justLinked = false
        close()
    }
}
