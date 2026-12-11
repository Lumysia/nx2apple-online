import SwiftUI
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

extension Notification.Name {
    package static let openFriendsTab = OnlineLinks.showFriends
}

/// The online settings in one page, on the Friends page (its gear) and reached from My profile: read receipts, email delivery,
/// the network check, and the relays and boards this device uses.
struct OnlineSettingsPage: View {
    @ObservedObject private var friends: OnlineFriends
    @EnvironmentObject private var loc: Localizer
    @State private var checking = false
    @State private var report: String?
    @State private var receipts = true

    init(friends: OnlineFriends = .shared, report: String? = nil) {
        self.friends = friends
        _report = State(initialValue: report)
    }

    var body: some View {
        CardPageHeading(loc.t("online.settings.title"), note: loc.t("online.settings.note"))
        ForEach(OnlineSettingsPart.allCases, id: \.self) { part in
            section(part)
        }
    }

    @ViewBuilder private func section(_ part: OnlineSettingsPart) -> some View {
        switch part {
        case .chats: chats
        case .email: if friends.p2p.ready { EmailCard() }
        case .networkCheck: networkCheck
        case .relays: RelayListCard(kind: .relay)
        case .boards: RelayListCard(kind: .board)
        case .pkarr: RelayListCard(kind: .pkarr)
        }
    }

    private var chats: some View {
        CardGroup(loc.t("online.settings.chats")) {
            CardRow(loc.t("online.settings.readReceipts"), detail: loc.t("online.settings.readReceiptsNote")) {
                Toggle(loc.t("online.settings.readReceipts"), isOn: Binding(get: { receipts }, set: setReceipts))
                    .labelsHidden().toggleStyle(LauncherSwitchStyle())
                    .disabled(!friends.p2p.ready)
                    .padTarget("online.settings.receipts", scope: "main", enabled: friends.p2p.ready) { setReceipts(!receipts) }
            }
        }
        .task { receipts = await friends.p2p.readReceipts() }
    }

    private var networkCheck: some View {
        CardGroup(loc.t("online.networkCheck.title")) {
            CardRow(loc.t("online.networkCheck.title"), detail: loc.t("online.networkCheck.detail")) {
                HStack(spacing: DS.Space.s) {
                    if checking { ProgressView().controlSize(.small) }
                    Button(loc.t(checking ? "online.networkCheck.running" : "online.networkCheck.run"), action: check)
                        .disabled(checking)
                        .padTarget("online.networkCheck", scope: "main", enabled: !checking, activate: check)
                }
            }
            if let report { reportBox(report) }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func setReceipts(_ on: Bool) {
        receipts = on
        Task { await friends.p2p.setReadReceipts(on) }
    }

    private func reportBox(_ text: String) -> some View {
        VStack(alignment: .trailing, spacing: DS.Space.s) {
            ScrollView([.vertical, .horizontal]) {
                Text(text).font(.mono(12)).foregroundStyle(DS.Color.textPrimary)
                    .textSelection(.enabled).fixedSize()
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(DS.Space.s)
            }
            .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 260)
            .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(DS.Color.separator))
            .accessibilityLabel(loc.t("online.networkCheck.title"))
            .accessibilityValue(text)
            Button { copy(text) } label: { Label(loc.t("online.networkCheck.copy"), systemImage: "doc.on.doc") }
                .padTarget("online.networkCheck.copy", scope: "main") { copy(text) }
        }
        .padding(.horizontal, DS.Space.m).padding(.bottom, DS.Space.m)
    }

    private func check() {
        guard !checking else { return }
        checking = true
        Task {
            report = await friends.p2p.networkCheck() ?? loc.t("online.networkCheck.notReady")
            checking = false
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

}
