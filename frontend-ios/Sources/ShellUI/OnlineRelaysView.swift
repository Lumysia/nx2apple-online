import OnlineKit
import SwiftUI

struct OnlineRelaysView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                RelayListSection(kind: .relay)
                RelayListSection(kind: .board)
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Relays"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }
                        .accessibilityIdentifier("relays.done")
                        .shellTarget("onl.relays.done", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
        }
        .onlineSheet("onl.relays.done")
        .presentationSizing(.page)
    }
}

struct RelayListSection: View {
    let kind: OnlineRelays.Kind
    @ObservedObject private var relays = OnlineRelays.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @State private var draft = ""
    @State private var checking = false
    @State private var outcome: RelayAdded?

    private var name: String { kind == .relay ? "relays" : "boards" }
    private var canAdd: Bool { !checking && !draft.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let list = relays.list(kind)
        Section {
            if list.isEmpty {
                Text(kind == .relay ? ShellStrings.text("No relays. Only direct connections work.")
                                    : ShellStrings.text("No boards. Players are found through the DHT only."))
                    .foregroundStyle(.secondary)
            }
            ForEach(list, id: \.self) { url in row(url) }
            if !relays.canRemove(kind) {
                Text(ShellStrings.text("Keep at least one relay. Without one, friends on strict networks cannot reach you."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                TextField(String(kind == .relay ? "https://relay.example.org" : "wss://relay.example.org"), text: $draft)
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
                    .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black).controlSize(.small)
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
            Text(kind == .relay ? ShellStrings.text("Relays") : ShellStrings.text("Boards"))
        } footer: {
            Text(kind == .relay
                 ? ShellStrings.text("Connections that cannot go direct pass through a relay. Add one that works where you are, or remove one that doesn't. Changes apply at once, on this device only.")
                 : ShellStrings.text("Boards are Nostr relays where players find each other and leave messages. Friends and rooms also work without them, through the DHT. Changes apply at once, on this device only."))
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
                .buttonStyle(.bordered).controlSize(.small)
                .disabled(!relays.canRemove(kind))
                .accessibilityIdentifier("\(name).remove.\(url)")
                .shellTarget("onl.\(name).remove.\(url)", enabled: relays.canRemove(kind), radius: ShellFocusTarget.capsule) { remove(url) }
        }
    }

    @ViewBuilder private var message: some View {
        switch outcome {
        case .notAnAddress?:
            Text(kind == .relay ? ShellStrings.text("A relay address starts with https://") : ShellStrings.text("A board address starts with wss://"))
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
