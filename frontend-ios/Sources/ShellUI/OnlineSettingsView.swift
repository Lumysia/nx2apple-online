import BurrowModel
import OnlineKit
import SwiftUI

struct OnlineSettingsView: View {
    @ObservedObject private var p2p = P2PFriends.shared
    @State private var readReceipts = true
    @State private var checkingNetwork = false

    var body: some View {
        NavigationStack {
            Form {
                ForEach(OnlineSettingsPart.allCases, id: \.self) { part($0) }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Online settings"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    OnlineSheetDoneButton(id: "onl.settings.done").accessibilityIdentifier("onlineSettings.done")
                }
            }
            .task { readReceipts = await p2p.readReceipts() }
            .sheet(isPresented: $checkingNetwork) { NetworkCheckView() }
        }
        .onlineSheet("onl.settings.done")
        .presentationSizing(.page)
    }

    @ViewBuilder private func part(_ part: OnlineSettingsPart) -> some View {
        switch part {
        case .chats:
            Section {
                Toggle(ShellStrings.text("Read receipts"), isOn: Binding(get: { readReceipts }, set: setReadReceipts))
                    .toggleStyle(NativeCreamToggleStyle())
                    .accessibilityIdentifier("onlineSettings.readReceipts")
                    .shellTarget("onl.settings.readReceipts") { setReadReceipts(!readReceipts) }
            } header: {
                Text(ShellStrings.text("Chats"))
            } footer: {
                Text(ShellStrings.text("Friends see when you read their messages, and you see when they read yours. Off for one, off for both."))
            }
        case .email:
            EmailSettingsSections(p2p: p2p)
        case .networkCheck:
            Section {
                Button { checkingNetwork = true } label: {
                    Label(ShellStrings.text("Network check"), systemImage: "network").labelStyle(SettingsRowLabelStyle())
                }
                .accessibilityIdentifier("onlineSettings.network")
                .shellTarget("onl.settings.network") { checkingNetwork = true }
            }
        case .relays:
            RelayListSection(kind: .relay)
        case .boards:
            RelayListSection(kind: .board)
        case .pkarr:
            RelayListSection(kind: .pkarr)
        }
    }

    private func setReadReceipts(_ on: Bool) {
        readReceipts = on
        Task { await p2p.setReadReceipts(on) }
    }
}

struct OnlineSettingsButton: View {
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            Label(ShellStrings.text("Online settings"), systemImage: "gearshape")
        }
        .accessibilityIdentifier("onlineSettings.open")
        .shellTarget("onl.settings.open", radius: ShellFocusTarget.capsule) { open = true }
        .sheet(isPresented: $open) { OnlineSettingsView() }
    }
}

struct OnlineSettingsSection: View {
    @State private var open = false

    var body: some View {
        Section {
            Button { open = true } label: {
                Label(ShellStrings.text("Online settings"), systemImage: "gearshape").labelStyle(SettingsRowLabelStyle())
            }
            .accessibilityIdentifier("profile.onlineSettings")
            .shellTarget("onl.profile.onlineSettings") { open = true }
            .sheet(isPresented: $open) { OnlineSettingsView() }
        }
    }
}

struct RelayListSection: View {
    let kind: Relays.Kind
    @ObservedObject private var relays = Relays.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @State private var draft = ""
    @State private var checking = false
    @State private var outcome: RelayAdded?

    private var name: String { kind.focusName }
    private var canAdd: Bool { !checking && !draft.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let list = relays.list(kind)
        Section {
            if list.isEmpty {
                Text(kind.none)
                    .foregroundStyle(.secondary)
            }
            ForEach(list, id: \.self) { url in row(url) }
            if !relays.canRemove(kind) {
                Text(ShellStrings.text("Keep at least one relay. Without one, friends on strict networks cannot reach you."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                TextField(kind.placeholder, text: $draft)
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit { add(anyway: false) }
                    .accessibilityLabel(ShellStrings.text("Address"))
                    .accessibilityIdentifier("\(name).address")
                if checking { ProgressView() }
                Button(checking ? ShellStrings.text("Checking…") : ShellStrings.text("Add")) { add(anyway: false) }
                    .buttonStyle(.bordered).controlSize(.small)
                    .disabled(!canAdd)
                    .accessibilityIdentifier("\(name).add")
                    .shellTarget("onl.\(name).add", enabled: canAdd, radius: ShellFocusTarget.capsule) { add(anyway: false) }
            }
            message
            if !relays.usesDefaults(kind) {
                Button(ShellStrings.text("Restore defaults"), action: restore)
                    .accessibilityIdentifier("\(name).restore")
                    .shellTarget("onl.\(name).restore", action: restore)
            }
        } header: {
            Text(kind.title)
        } footer: {
            Text(kind.note)
        }
        .onChange(of: draft) { _, _ in outcome = nil }
    }

    private func row(_ url: String) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: url).font(.footnote.monospaced()).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                if relays.isDefault(url, kind) {
                    Text(ShellStrings.text("Default")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Button(ShellStrings.text("Remove"), role: .destructive) { remove(url) }
                .onlineDestructiveButton().controlSize(.small)
                .disabled(!relays.canRemove(kind))
                .accessibilityIdentifier("\(name).remove.\(url)")
                .shellTarget("onl.\(name).remove.\(url)", enabled: relays.canRemove(kind), radius: ShellFocusTarget.capsule) { remove(url) }
        }
    }

    @ViewBuilder private var message: some View {
        switch outcome {
        case .notAnAddress?:
            Text(kind.notAddress)
                .font(.footnote).foregroundStyle(.orange)
        case .already?:
            Text(ShellStrings.text("This one is already in the list.")).font(.footnote).foregroundStyle(.secondary)
        case .unreachable(let note)?:
            Text(ShellStrings.text("It did not answer (\(note)).")).font(.footnote).foregroundStyle(.orange)
            Button(ShellStrings.text("Add anyway")) { add(anyway: true) }
                .accessibilityIdentifier("\(name).addAnyway")
                .shellTarget("onl.\(name).addAnyway") { add(anyway: true) }
        case .added?, nil:
            EmptyView()
        }
    }

    private func add(anyway: Bool) {
        let text = draft
        guard !checking, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        checking = true
        Task {
            let result = await p2p.addRelay(text, kind, anyway: anyway)
            checking = false
            guard draft == text else { return }
            outcome = result
            if result == .added { draft = "" }
        }
    }

    private func remove(_ url: String) { Task { await p2p.removeRelay(url, kind) } }

    private func restore() { Task { await p2p.restoreRelays(kind) } }
}

struct OnlineSheetDoneButton: View {
    let id: String
    @Environment(\.closeOnlineSheet) private var close

    var body: some View {
        Button(ShellStrings.text("Done")) { close() }
            .shellTarget(id, radius: ShellFocusTarget.capsule) { close() }
    }
}

private extension Relays.Kind {
    var focusName: String {
        switch self {
        case .relay: "relays"
        case .board: "boards"
        case .pkarr: "pkarr"
        }
    }

    var title: String {
        switch self {
        case .relay: ShellStrings.text("Relays")
        case .board: ShellStrings.text("Boards")
        case .pkarr: ShellStrings.text("Pkarr relays")
        }
    }

    var none: String {
        switch self {
        case .relay: ShellStrings.text("No relays. Only direct connections work.")
        case .board: ShellStrings.text("No boards. Players are found through the DHT only.")
        case .pkarr: ShellStrings.text("No Pkarr relays. This device is found through the DHT only.")
        }
    }

    var note: String {
        switch self {
        case .relay: ShellStrings.text("Connections that cannot go direct pass through a relay. Add one that works where you are, or remove one that doesn't. Changes apply at once, on this device only.")
        case .board: ShellStrings.text("Boards are Nostr relays where players find each other and leave messages. Friends and rooms also work without them, through the DHT. Changes apply at once, on this device only.")
        case .pkarr: ShellStrings.text("Pkarr relays publish where this device can be reached, next to the DHT, so friends and rooms find it faster. Changes apply at once, on this device only.")
        }
    }

    var notAddress: String {
        switch self {
        case .relay: ShellStrings.text("A relay address starts with https://")
        case .board: ShellStrings.text("A board address starts with wss://")
        case .pkarr: ShellStrings.text("A Pkarr relay address starts with https://")
        }
    }

    var placeholder: String {
        switch self {
        case .relay, .pkarr: "https://relay.example.org"
        case .board: "wss://relay.example.org"
        }
    }
}
