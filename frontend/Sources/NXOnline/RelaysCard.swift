import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

package struct RelaysCards: View {
    package init() {}

    package var body: some View {
        RelayListCard(kind: .relay)
        RelayListCard(kind: .board)
    }
}

struct RelayListCard: View {
    let kind: OnlineRelays.Kind
    @ObservedObject private var relays = OnlineRelays.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @EnvironmentObject private var loc: Localizer
    @State private var draft = ""
    @State private var checking = false
    @State private var outcome: RelayAdded?
    @State private var changed = false

    private var name: String { kind == .relay ? "relays" : "boards" }

    private func pick(_ relay: String, _ board: String) -> String { kind == .relay ? relay : board }

    var body: some View {
        let list = relays.list(kind)
        CardGroup(loc.t(pick("online.relays.title", "online.boards.title")), footnote: loc.t(pick("online.relays.note", "online.boards.note"))) {
            if list.isEmpty {
                CardRow(loc.t(pick("online.relays.none", "online.boards.none"))) { EmptyView() }
            }
            ForEach(Array(list.enumerated()), id: \.element) { index, url in
                if index > 0 { CardDivider() }
                row(url)
            }
            CardDivider()
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    OnlineField(placeholder: kind == .relay ? "https://relay.example.org" : "wss://relay.example.org", text: $draft,
                                label: loc.t("online.relays.address"), onSubmit: { add(anyway: false) })
                    if checking { ProgressView().controlSize(.small) }
                    Button(loc.t(checking ? "online.relays.checking" : "online.relays.add")) { add(anyway: false) }
                        .disabled(checking || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                        .padTarget("online.\(name).add", scope: "main", enabled: !checking) { add(anyway: false) }
                        .launcherRowControls()
                }
                message
                if changed, case .friends(let reason)? = p2p.notice {
                    DSRowMessageView(.warning(reason))
                }
                if !relays.usesDefaults(kind) {
                    HStack {
                        Spacer(minLength: DS.Space.s)
                        Button(loc.t("online.relays.restore"), action: restore)
                            .padTarget("online.\(name).restore", scope: "main", activate: restore)
                    }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
        .onChange(of: draft) { _ in outcome = nil }
    }

    private func row(_ url: String) -> some View {
        HStack(spacing: DS.Space.s) {
            Text(url).font(.mono(12)).foregroundStyle(DS.Color.textPrimary).lineLimit(1).truncationMode(.middle)
                .textSelection(.enabled)
            if relays.isDefault(url, kind) {
                Text(loc.t("online.relays.default")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
            }
            Spacer(minLength: DS.Space.s)
            Button(loc.t("online.relays.remove")) { remove(url) }
                .disabled(!relays.canRemove(kind))
                .help(relays.canRemove(kind) ? "" : loc.t("online.relays.keepOne"))
                .padTarget("online.\(name).remove.\(url)", scope: "main", enabled: relays.canRemove(kind)) { remove(url) }
        }
        .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
    }

    @ViewBuilder private var message: some View {
        switch outcome {
        case .notAnAddress?:
            DSRowMessageView(.warning(loc.t(pick("online.relays.notAddress", "online.boards.notAddress"))))
        case .already?:
            DSRowMessageView(.info(loc.t("online.relays.already")))
        case .unreachable(let note)?:
            VStack(alignment: .leading, spacing: DS.Space.s) {
                DSRowMessageView(.warning(String(format: loc.t("online.relays.unreachable"), note)))
                Button(loc.t("online.relays.addAnyway")) { add(anyway: true) }
                    .padTarget("online.\(name).addAnyway", scope: "main") { add(anyway: true) }
            }
        case .added?, nil:
            EmptyView()
        }
    }

    private func add(anyway: Bool) {
        let text = draft
        guard !checking, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        checking = true
        changed = true
        Task {
            let result = await p2p.addRelay(text, kind, anyway: anyway)
            checking = false
            guard draft == text else { return }
            outcome = result
            if result == .added { draft = "" }
        }
    }

    private func remove(_ url: String) {
        changed = true
        Task { await p2p.removeRelay(url, kind) }
    }

    private func restore() {
        changed = true
        Task { await p2p.restoreRelays(kind) }
    }
}
