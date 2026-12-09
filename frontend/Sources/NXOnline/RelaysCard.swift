import SwiftUI
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

package struct RelaysCards: View {
    package init() {}

    package var body: some View {
        RelayListCard(kind: .relay)
        RelayListCard(kind: .board)
        RelayListCard(kind: .pkarr)
    }
}

struct RelayListCard: View {
    let kind: Relays.Kind
    @ObservedObject private var relays = Relays.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @EnvironmentObject private var loc: Localizer
    @State private var draft = ""
    @State private var checking = false
    @State private var outcome: RelayAdded?
    @State private var changed = false

    private var name: String {
        switch kind {
        case .relay: "relays"
        case .board: "boards"
        case .pkarr: "pkarr"
        }
    }

    private var placeholder: String { kind == .board ? "wss://relay.example.org" : "https://relay.example.org" }

    private var keys: (title: String, note: String, none: String, notAddress: String) {
        switch kind {
        case .relay: ("online.relays.title", "online.relays.note", "online.relays.none", "online.relays.notAddress")
        case .board: ("online.boards.title", "online.boards.note", "online.boards.none", "online.boards.notAddress")
        case .pkarr: ("online.pkarr.title", "online.pkarr.note", "online.pkarr.none", "online.pkarr.notAddress")
        }
    }

    var body: some View {
        let list = relays.list(kind)
        CardGroup(loc.t(keys.title), footnote: loc.t(keys.note)) {
            if list.isEmpty {
                CardRow(loc.t(keys.none)) { EmptyView() }
            }
            ForEach(Array(list.enumerated()), id: \.element) { index, url in
                if index > 0 { CardDivider() }
                row(url)
            }
            CardDivider()
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    OnlineField(placeholder: placeholder, text: $draft,
                                label: loc.t("online.relays.address"), onSubmit: { add(anyway: false) })
                    if checking { ProgressView().controlSize(.small) }
                    Button(loc.t(checking ? "online.relays.checking" : "online.relays.add")) { add(anyway: false) }
                        .disabled(checking || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                        .padTarget("online.\(name).add", scope: "main", enabled: !checking) { add(anyway: false) }
                        .launcherRowControls()
                }
                message
                if changed, let reason = p2p.notice?.reason {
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
            DSRowMessageView(.warning(loc.t(keys.notAddress)))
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
