import CoreImage.CIFilterBuiltins
import BurrowModel
import OnlineKit
import SwiftUI

struct PlayerGateSections: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    var showsFace = true

    init(friends: OnlineFriends, showsFace: Bool = true) {
        self.friends = friends
        self.showsFace = showsFace
        p2p = friends.p2p
    }

    var body: some View {
        if p2p.offline {
            OfflineProfileSection(showsFace: showsFace)
        } else {
            PlayerSetupSection(p2p: p2p)
        }
        ForgetIdentitySection(friends: friends)
    }
}

struct ForgetIdentitySection: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @State private var forgetting = false

    init(friends: OnlineFriends) {
        self.friends = friends
        p2p = friends.p2p
    }

    private var canForget: Bool {
        switch p2p.phase {
        case .ready, .removed, .failed: true
        case .closed, .opening, .needsSetup: false
        }
    }

    var body: some View {
        if canForget {
            Section {
                DestructiveRowButtons(items: [
                    .init(title: ShellStrings.text("Forget this identity"), symbol: "person.crop.circle.badge.xmark", id: "friends.forget") { forgetting = true },
                ])
            } footer: {
                Text(ShellStrings.text("Connections that cannot go direct use public relays. You can change them in Settings, under Relays."))
            }
            .confirmationDialog(ShellStrings.text("Forget this identity? Your key, your friends and your name are deleted from this device, and you start again as someone new."),
                                isPresented: $forgetting, titleVisibility: .visible) {
                Button(ShellStrings.text("Forget this identity"), role: .destructive) {
                    Task { await p2p.forget(); await friends.reload() }
                }
                Button(ShellStrings.text("Cancel"), role: .cancel) {}
            }
        }
    }
}

struct PlayerSetupSection: View {
    @ObservedObject var p2p: P2PFriends
    @ObservedObject private var profiles = OnlineProfiles.shared
    @State private var name = ""
    @State private var choosingAvatar = false
    @State private var having = false
    @State private var deviceName = P2PFriends.deviceLabel
    @State private var phrase = ""

    var body: some View {
        Section {
            switch p2p.phase {
            case .closed, .opening:
                HStack(spacing: 12) {
                    ProgressView()
                    Text(ShellStrings.text("Starting…")).foregroundStyle(.secondary)
                }
            case .failed(let reason):
                Text(ShellStrings.text("Friends could not start: \(reason)")).foregroundStyle(.secondary)
                Button(ShellStrings.text("Try again")) { Task { await p2p.open() } }
                    .accessibilityIdentifier("friends.setup.retry")
                    .shellTarget("onl.friends.setup.retry") { Task { await p2p.open() } }
            case .removed:
                Text(ShellStrings.text("This device was removed from your player. Forget it below to start again."))
                    .foregroundStyle(.secondary)
            case .needsSetup, .ready:
                if let linking = p2p.linking {
                    LinkingRows(p2p: p2p, linking: linking)
                } else if having {
                    haveOne
                } else {
                    start
                }
            }
            if let reason = p2p.notice?.reason {
                Text(reason).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text(ShellStrings.text("Your player"))
        } footer: {
            if p2p.phase == .needsSetup, !having, p2p.linking == nil {
                Text(ShellStrings.text("Friends find you by a key made on this device. Make a new player, or bring the one you already have from another device."))
            }
        }
        .onAppear(perform: suggestName)
    }

    @ViewBuilder
    private var start: some View {
        Button { choosingAvatar = true } label: {
            HStack(spacing: 12) {
                profiles.face(profiles.current, size: 44)
                Text(ShellStrings.text("Change avatar"))
            }
        }
        .accessibilityIdentifier("friends.setup.avatar")
        .shellTarget("onl.friends.setup.avatar") { choosingAvatar = true }
        .sheet(isPresented: $choosingAvatar) { AvatarChooserView() }
        TextField(ShellStrings.text("Name (optional)"), text: $name)
            .submitLabel(.done)
            .onSubmit(create)
            .accessibilityIdentifier("friends.setup.name")
        Button(ShellStrings.text("Create my player"), action: create)
            .disabled(p2p.busy)
            .accessibilityIdentifier("friends.setup.create")
            .shellTarget("onl.friends.setup.create", enabled: !p2p.busy, action: create)
        Button(ShellStrings.text("I already have one")) { having = true }
            .accessibilityIdentifier("friends.setup.have")
            .shellTarget("onl.friends.setup.have") { having = true }
    }

    @ViewBuilder
    private var haveOne: some View {
        Text(ShellStrings.text("On a device that already has your player, open My profile, then Devices, and add this one with the code it shows here."))
            .foregroundStyle(.secondary)
        TextField(ShellStrings.text("This device's name"), text: $deviceName)
            .accessibilityIdentifier("friends.setup.deviceName")
        Button(ShellStrings.text("Link from another device")) { Task { await p2p.linkThisDeviceAndSync(name: deviceName) } }
            .disabled(p2p.busy)
            .accessibilityIdentifier("friends.setup.link")
            .shellTarget("onl.friends.setup.link", enabled: !p2p.busy) { Task { await p2p.linkThisDeviceAndSync(name: deviceName) } }
        Text(ShellStrings.text("No other device left? Type the 24 words of your recovery key."))
            .foregroundStyle(.secondary)
        TextField(ShellStrings.text("24 words"), text: $phrase, axis: .vertical)
            .lineLimit(2...5)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .accessibilityIdentifier("friends.setup.phrase")
        Button(ShellStrings.text("Recover")) { Task { await p2p.recover(phrase: phrase) } }
            .disabled(p2p.busy || phrase.split(whereSeparator: \.isWhitespace).count != 24)
            .accessibilityIdentifier("friends.setup.recover")
            .shellTarget("onl.friends.setup.recover", enabled: !p2p.busy && phrase.split(whereSeparator: \.isWhitespace).count == 24) {
                Task { await p2p.recover(phrase: phrase) }
            }
        Button(ShellStrings.text("Cancel")) { having = false }
            .accessibilityIdentifier("friends.setup.cancel")
            .shellTarget("onl.friends.setup.cancel") { having = false }
    }

    private func create() {
        Task {
            await p2p.create(name: name)
            await OnlineProfiles.shared.shareCurrentPicture()
        }
    }

    private func suggestName() {
        let profiles = OnlineProfiles.shared
        guard name.isEmpty, profiles.current != OnlineProfiles.defaultID else { return }
        name = profiles.known.first { $0.id == profiles.current }?.name ?? ""
    }
}

struct LinkingRows: View {
    @ObservedObject var p2p: P2PFriends
    let linking: P2PFriends.Linking

    var body: some View {
        if !linking.link.isEmpty {
            VStack(spacing: 12) {
                if let qr = QRCode.image(linking.link) {
                    Image(qr, scale: 1, label: Text(ShellStrings.text("QR code of the link")))
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 160, height: 160)
                        .padding(8)
                        .background(.white, in: RoundedRectangle(cornerRadius: 8))
                }
                Text(verbatim: linking.code)
                    .font(.largeTitle.monospaced().weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .textSelection(.enabled)
                Text(ShellStrings.text("Type this code on your other device, or scan it there."))
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        if linking.words.isEmpty {
            HStack(spacing: 12) {
                ProgressView()
                Text(ShellStrings.text("Waiting for the other device…")).foregroundStyle(.secondary)
            }
            Button(ShellStrings.text("Cancel")) { p2p.cancelLink() }
                .accessibilityIdentifier("friends.link.cancel")
                .shellTarget("onl.friends.link.cancel") { p2p.cancelLink() }
        } else {
            Text(ShellStrings.text("Do these words match the other screen?"))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(linking.words, id: \.self) { word in
                    Text(verbatim: word)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(.quaternary, in: Capsule())
                }
            }
            if linking.confirmed {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(ShellStrings.text("Waiting for your other device to confirm…")).foregroundStyle(.secondary)
                }
            } else {
                Button { p2p.answerLink(true) } label: {
                    Text(ShellStrings.text("They match")).frame(maxWidth: .infinity, minHeight: 26)
                }
                .onlinePrimaryButton()
                .controlSize(.large)
                .accessibilityIdentifier("friends.link.same")
                .shellTarget("onl.friends.link.same", radius: ShellFocusTarget.capsule) { p2p.answerLink(true) }
                Button { p2p.answerLink(false) } label: {
                    Text(ShellStrings.text("They don't match")).frame(maxWidth: .infinity, minHeight: 26)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("friends.link.different")
                .shellTarget("onl.friends.link.different", radius: ShellFocusTarget.capsule) { p2p.answerLink(false) }
            }
        }
    }
}

struct RecoveryPhraseSection: View {
    @ObservedObject var p2p: P2PFriends
    let phrase: String

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(Array(phrase.split(separator: " ").enumerated()), id: \.offset) { index, word in
                    HStack(spacing: 6) {
                        Text(verbatim: String(index + 1))
                            .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                            .frame(width: 22, alignment: .trailing)
                        Text(verbatim: String(word)).font(.body.monospaced())
                    }
                }
            }
            .textSelection(.enabled)
            CopyButton(id: "friends.phrase.copy", title: ShellStrings.text("Copy"), copiedTitle: ShellStrings.text("Copied"), action: copy)
                .accessibilityIdentifier("friends.phrase.copy")
                .shellTarget("onl.friends.phrase.copy", action: copy)
            Button(ShellStrings.text("I saved them")) { p2p.dismissRecoveryPhrase() }
                .accessibilityIdentifier("friends.phrase.done")
                .shellTarget("onl.friends.phrase.done") { p2p.dismissRecoveryPhrase() }
        } header: {
            Text(ShellStrings.text("Save your recovery key"))
        } footer: {
            Text(ShellStrings.text("These 24 words bring your player back if every device is lost. Write them down somewhere safe. They are shown only now."))
        }
    }

    private func copy() {
        #if os(iOS)
        UIPasteboard.general.string = phrase
        #endif
        CopyFeedback.shared.flash("friends.phrase.copy")
    }
}

struct DevicesSection: View {
    @ObservedObject var p2p: P2PFriends
    @State private var adding = false
    @State private var removing: String?
    @State private var renaming: OwnDevice?
    @State private var newName = ""
    @State private var ringing: String?

    var body: some View {
        Section {
            if p2p.keeper {
                Button { p2p.justLinked = false; adding = true } label: {
                    Label(ShellStrings.text("Add a device"), systemImage: "plus").labelStyle(SettingsRowLabelStyle())
                }
                .disabled(p2p.busy || p2p.linking != nil)
                .accessibilityIdentifier("friends.devices.add")
                .shellTarget("onl.friends.devices.add", enabled: !p2p.busy && p2p.linking == nil) { p2p.justLinked = false; adding = true }
            }
            ForEach(p2p.devices, id: \.device) { device in
                HStack(spacing: 12) {
                    Button { ringing = device.device } label: { DeviceRingPreview(ring: device.color, size: 40) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(ShellStrings.text("Ring color"))
                        .accessibilityIdentifier("friends.devices.ring.\(device.device)")
                        .shellTarget("onl.friends.devices.ring.\(device.device)") { ringing = device.device }
                        .popover(isPresented: Binding(get: { ringing == device.device }, set: { if !$0 { ringing = nil } })) {
                            RingPicker(selected: device.color) { color in
                                ringing = nil
                                Task { await p2p.setRing(device, color: color) }
                            }
                            .presentationCompactAdaptation(.popover)
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: device.label).lineLimit(1)
                        Text(verbatim: detail(device)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    Menu {
                        Button { newName = device.label; renaming = device } label: { Label(ShellStrings.text("Rename"), systemImage: "pencil") }
                        Button { ringing = device.device } label: { Label(ShellStrings.text("Ring color"), systemImage: "circle.dashed") }
                        if p2p.keeper, !device.this {
                            Button(role: .destructive) { removing = device.device } label: { Label(ShellStrings.text("Remove"), systemImage: "trash") }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(ShellStrings.text("More options"))
                    .accessibilityIdentifier("friends.devices.menu.\(device.device)")
                }
            }
            if !p2p.keeper {
                Text(ShellStrings.text("Devices are added and removed on your keeper device.")).foregroundStyle(.secondary)
            }
        } header: {
            Text(ShellStrings.text("Devices"))
        }
        .sheet(isPresented: $adding) { AddDeviceSheet(p2p: p2p) { adding = false } }
        .alert(ShellStrings.text("Rename"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(ShellStrings.text("Name"), text: $newName)
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
            Button(ShellStrings.text("Save")) {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                if let device = renaming, !name.isEmpty { Task { await p2p.renameDevice(device.device, label: name) } }
            }
        }
        .confirmationDialog(removeQuestion, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            if let device = removing {
                Button(ShellStrings.text("Remove"), role: .destructive) { Task { await p2p.removeDevice(device) } }
            }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        }
    }

    private var removeQuestion: String {
        let label = p2p.devices.first { $0.device == removing }?.label ?? ""
        return ShellStrings.text("Remove \(label) from your player?")
    }

    private func detail(_ device: OwnDevice) -> String {
        var parts: [String] = []
        if device.this { parts.append(ShellStrings.text("This device")) }
        if device.keeper { parts.append(ShellStrings.text("Keeper")) }
        if !device.this {
            switch P2PFriends.seen(device) {
            case .now: parts.append(ShellStrings.text("Online now"))
            case .at(let date): parts.append(ShellStrings.text("Last seen \(date.formatted(date: .abbreviated, time: .shortened))"))
            case .never: parts.append(ShellStrings.text("Not seen yet"))
            }
        }
        return parts.joined(separator: " · ")
    }
}

struct DeviceRingPreview: View {
    let ring: String?
    var size: CGFloat
    @ObservedObject private var profiles = OnlineProfiles.shared

    var body: some View {
        ZStack {
            if let ring, let color = Color(profileHex: ring) {
                color
                profiles.face(profiles.current, size: size * 0.8)
            } else {
                profiles.face(profiles.current, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.2))
        .accessibilityHidden(true)
    }
}

struct RingPicker: View {
    let selected: String?
    let pick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ShellStrings.text("Ring color")).font(.headline)
            Text(ShellStrings.text("Games played from this device show your picture in this ring.")).font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 12), count: 4), spacing: 12) {
                ForEach(Array(AvatarAnimals.rings.enumerated()), id: \.element) { index, ring in
                    let chosen = selected?.uppercased() == ring.uppercased()
                    Button { pick(ring) } label: {
                        Circle().fill(Color(profileHex: ring) ?? .gray)
                            .frame(width: 34, height: 34)
                            .padding(3)
                            .overlay(Circle().strokeBorder(chosen ? Color.primary : .clear, lineWidth: 2.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ShellStrings.text("Ring \(String(index + 1))"))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
        .padding(16)
        .frame(width: 236)
    }
}

struct AddDeviceSheet: View {
    @ObservedObject var p2p: P2PFriends
    let close: () -> Void
    @State private var code = ""
    @State private var asKeeper = false
    @State private var started = false

    var body: some View {
        NavigationStack {
            Form {
                if let linking = p2p.linking {
                    Section { LinkingRows(p2p: p2p, linking: linking) }
                } else if started && p2p.justLinked {
                    Section { Label(ShellStrings.text("Device added."), systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                } else {
                    Section {
                        TextField("XXXX-XXXX", text: $code)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.characters)
                            #endif
                            .onSubmit(add)
                            .accessibilityIdentifier("friends.devices.code")
                        Button(ShellStrings.text("Add device"), action: add)
                            .disabled(code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || p2p.busy)
                            .accessibilityIdentifier("friends.devices.addConfirm")
                            .shellTarget("onl.friends.devices.addConfirm", enabled: !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !p2p.busy,
                                         action: add)
                    } footer: {
                        Text(ShellStrings.text("On the other device, open Friends, choose I already have one, and type the code it shows here."))
                    }
                    Section {
                        Toggle(ShellStrings.text("Make it the keeper"), isOn: $asKeeper)
                            .toggleStyle(NativeCreamToggleStyle())
                            .accessibilityIdentifier("friends.devices.asKeeper")
                            .shellTarget("onl.friends.devices.asKeeper") { asKeeper.toggle() }
                    }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Add a device"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(started && p2p.justLinked ? ShellStrings.text("Done") : ShellStrings.text("Cancel"), action: finish)
                        .shellTarget("onl.friends.devices.finish", radius: ShellFocusTarget.capsule, action: finish)
                }
            }
        }
        .onlineSheet("onl.friends.devices.finish", back: finish)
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

enum QRCode {
    static func image(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
