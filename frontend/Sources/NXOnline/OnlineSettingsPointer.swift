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

    package init(friends: OnlineFriends = .shared) { self.friends = friends }

    package var body: some View {
        CardGroup(loc.t("online.title")) {
            CardRow(loc.t("friends.moved"), detail: friendsDetail) {
                Button(loc.t("friends.openTab"), action: open)
                    .padTarget("online.friends", scope: "main", activate: open)
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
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
    private let chats: Bool

    package init(friends: OnlineFriends = .shared, chats: Bool = false) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.chats = chats
    }

    package var body: some View {
        ZStack { CountBadge(count: chats ? p2p.unreadMessages : friends.list.requests.count) }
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
        case .noRoom: return t("online.error.noRoom")
        case .roomClosed: return t("online.error.roomClosed")
        case .needsPlayer: return t("online.error.needsPlayer")
        case .roomBack: return t("online.error.roomBack")
        case .friends(let reason): return reason
        }
    }
}
