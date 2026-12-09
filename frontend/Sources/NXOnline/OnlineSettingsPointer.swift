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

package struct FriendsTabBadge: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var seen = RoomChatSeen.shared

    @MainActor package init(friends: OnlineFriends = .shared) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
    }

    package var body: some View {
        ZStack { CountBadge(count: p2p.attentionCount(seen)) }
        .task {
            guard NSClassFromString("XCTestCase") == nil else { return }
            await friends.p2p.open()
        }
    }
}

extension Localizer {
    func online(_ notice: OnlineNotice) -> String {
        switch notice {
        case .unreachable: return t("online.error.unreachable")
        case .notAnInvite: return t("online.friends.error.notAnInvite")
        case .ownInvite: return t("online.friends.error.ownCode")
        case .codeNotFound: return t("online.friends.error.codeNotFound")
        case .notACode: return t("online.friends.error.notACode")
        case .alreadyFriends: return t("online.friends.error.alreadyFriends")
        case .noRoom: return t("online.error.noRoom")
        case .roomClosed: return t("online.error.roomClosed")
        case .needsPlayer: return t("online.error.needsPlayer")
        case .roomBack: return t("online.error.roomBack")
        case .friends(let reason): return reason
        }
    }
}
