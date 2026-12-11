import SwiftUI
import NXCore
import NXLauncher
import NXModel
import BurrowKit
import BurrowModel
import OnlineKit

/// Email delivery in the online settings: on or off, how it is doing on this device, and the chatmail servers it uses.
struct EmailCard: View {
    @ObservedObject private var p2p = P2PFriends.shared
    @EnvironmentObject private var loc: Localizer
    @State private var draft = ""
    @State private var outcome: MailRelays.Added?

    var body: some View {
        CardGroup(loc.t("online.mail.title"), footnote: loc.t("online.mail.privacy")) {
            CardRow(loc.t("online.mail.on")) {
                Toggle(loc.t("online.mail.on"), isOn: Binding(get: { p2p.mail?.on ?? false }, set: setOn))
                    .labelsHidden().toggleStyle(LauncherSwitchStyle())
                    .disabled(p2p.mail == nil)
                    .padTarget("online.mail.on", scope: "main", enabled: p2p.mail != nil) { setOn(!(p2p.mail?.on ?? false)) }
            }
            CardDivider()
            CardRow(loc.t("online.mail.status"), detail: detail) {
                HStack(spacing: DS.Space.xs) {
                    Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(state).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            CardDivider()
            MailAccountRows(p2p: p2p)
            CardDivider()
            Text(loc.t("online.mail.servers")).font(DS.Font.footnote.weight(.semibold)).foregroundStyle(DS.Color.textSecondary)
                .padding(.horizontal, DS.Space.m).padding(.top, DS.Space.s)
            ForEach(p2p.mailServers, id: \.self) { server in row(server) }
            CardDivider()
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    OnlineField(placeholder: "nine.testrun.org", text: $draft, label: loc.t("online.mail.server"), onSubmit: add)
                    Button(loc.t("online.relays.add"), action: add)
                        .disabled(p2p.mail == nil || draft.trimmingCharacters(in: .whitespaces).isEmpty)
                        .padTarget("online.mail.add", scope: "main", enabled: p2p.mail != nil, activate: add)
                        .launcherRowControls()
                }
                switch outcome {
                case .notAServer?: DSRowMessageView(.warning(loc.t("online.mail.notAServer")))
                case .already?: DSRowMessageView(.info(loc.t("online.relays.already")))
                case .added?, nil: EmptyView()
                }
                if p2p.mail != nil, !MailRelays.usesDefaults(p2p.mailServers, defaults: p2p.mailDefaults) || p2p.mail?.account != nil {
                    HStack {
                        Spacer(minLength: DS.Space.s)
                        Button(loc.t("online.relays.restore"), action: restore)
                            .padTarget("online.mail.restore", scope: "main", activate: restore)
                    }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
        .onChange(of: draft) { _ in outcome = nil }
        .onAppear { p2p.loadMail() }
    }

    private var state: String {
        guard let status = p2p.mailStatus else { return loc.t("online.mail.off") }
        switch status.state {
        case .off: return loc.t("online.mail.off")
        case .starting: return loc.t("online.mail.starting")
        case .ready: return status.address.map { String(format: loc.t("online.mail.ready"), $0) } ?? loc.t("online.mail.readyNoAddress")
        case .failing: return loc.t("online.mail.failing")
        }
    }

    private var color: Color {
        switch p2p.mailStatus?.state {
        case .ready?: DS.Color.statusSuccess
        case .starting?: DS.Color.statusWarning
        case .failing?: DS.Color.statusError
        case .off?, nil: DS.Color.textTertiary
        }
    }

    private var detail: String {
        guard let status = p2p.mailStatus else { return "" }
        var lines: [String] = []
        if status.state == .failing, !status.note.isEmpty { lines.append(status.note) }
        if let received = status.received { lines.append(String(format: loc.t("online.mail.lastIn"), when(received))) }
        if let sent = status.sent { lines.append(String(format: loc.t("online.mail.lastOut"), when(sent))) }
        return lines.joined(separator: "\n")
    }

    private func when(_ seconds: UInt64) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: loc.lang.locales.first ?? loc.lang.code)
        formatter.unitsStyle = .full
        return formatter.localizedString(for: Date(timeIntervalSince1970: TimeInterval(seconds)), relativeTo: Date())
    }

    private func row(_ server: String) -> some View {
        let removable = MailRelays.canRemove(from: p2p.mailServers)
        return HStack(spacing: DS.Space.s) {
            Text(server).font(.mono(12)).foregroundStyle(DS.Color.textPrimary).lineLimit(1).textSelection(.enabled)
            if MailRelays.server(ofAddress: p2p.mailStatus?.address) == server {
                Text(loc.t("online.mail.inUse")).font(DS.Font.footnote).foregroundStyle(DS.Color.statusSuccess)
            } else if p2p.mailDefaults.contains(server) {
                Text(loc.t("online.relays.default")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
            }
            Spacer(minLength: DS.Space.s)
            Button(loc.t("online.relays.remove")) { remove(server) }
                .buttonStyle(DSDestructiveButtonStyle())
                .disabled(!removable)
                .help(removable ? "" : loc.t("online.mail.keepOne"))
                .padTarget("online.mail.remove.\(server)", scope: "main", enabled: removable) { remove(server) }
        }
        .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
    }

    private func setOn(_ on: Bool) { Task { await p2p.setMailOn(on) } }

    private func add() {
        let text = draft
        Task {
            let result = await p2p.addMailServer(text)
            guard draft == text else { return }
            outcome = result
            if result == .added { draft = "" }
        }
    }

    private func remove(_ server: String) { Task { await p2p.removeMailServer(server) } }

    private func restore() { Task { await p2p.restoreMailServers() } }
}
