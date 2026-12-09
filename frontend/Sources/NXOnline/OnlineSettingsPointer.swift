import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

extension Notification.Name {
    package static let openFriendsTab = OnlineLinks.showFriends
}

package struct OnlineSettingsPointer: View {
    @ObservedObject private var friends: OnlineFriends
    @EnvironmentObject private var loc: Localizer
    @State private var checking = false
    @State private var report: String?

    @MainActor package init(friends: OnlineFriends = .shared, report: String? = nil) {
        self.friends = friends
        _report = State(initialValue: report)
    }

    package var body: some View {
        CardGroup(loc.t("online.title")) {
            CardRow(loc.t("friends.moved"), detail: friendsDetail) {
                Button(loc.t("friends.openTab"), action: open)
                    .padTarget("online.friends", scope: "main", activate: open)
            }
            CardDivider()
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

    private func open() { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }

    private var friendsDetail: String {
        let online = friends.list.friends.filter { $0.presence.status != .offline }.count
        return friends.list.friends.isEmpty ? "" : String(format: loc.t("online.friends.summary"), String(online))
    }
}
