import BurrowModel
import OnlineKit
import SwiftUI

enum FriendsRoute: Hashable {
    case conversation(String)
    case profile(String)
    case addFriend
    case blocked
    case room
}

struct OnlineFriendsView: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @Environment(\.dismiss) private var dismiss
    @State private var route: FriendsRoute?
    @State private var column: NavigationSplitViewColumn

    init(friends: OnlineFriends = .shared, route: FriendsRoute? = nil) {
        self.friends = friends
        p2p = friends.p2p
        _route = State(initialValue: route)
        _column = State(initialValue: route == nil ? .sidebar : .detail)
    }

    var body: some View {
        Group {
            if p2p.ready {
                hub
            } else {
                NavigationStack {
                    Form { PlayerGateSections(friends: friends) }
                        .onlineForm()
                        .onlineTitle(ShellStrings.text("Friends"))
                        .toolbar {
                            ToolbarItem(placement: .primaryAction) { OnlineSettingsButton() }
                            ToolbarItem(placement: .confirmationAction) { doneButton }
                        }
                }
            }
        }
        .asksToRestartInRoom(p2p)
        .showsDeviceSync(p2p)
        .onlineSheet("onl.friends.done", back: { if route != nil { route = nil } else { dismiss() } })
        .presentationSizing(.page)
        .presentationDragIndicator(.visible)
    }

    private var hub: some View {
        NavigationSplitView(preferredCompactColumn: $column) {
            FriendsListView(friends: friends, selection: $route, close: { dismiss() })
        } detail: {
            NavigationStack { detail }
                .id(route)
        }
        .navigationSplitViewStyle(.balanced)
        .onChange(of: route) { _, new in column = new == nil ? .sidebar : .detail }
        .onChange(of: column) { _, new in
            if new == .sidebar { route = nil }
        }
    }

    @ViewBuilder private var detail: some View {
        switch route {
        case .conversation(let conversation):
            OnlineChatView(conversation: conversation, friends: friends, leave: { route = nil })
        case .profile(let person):
            if let player = friends.person(person) { FriendProfileView(friend: player, friends: friends) }
        case .addFriend:
            AddFriendView(friends: friends)
        case .blocked:
            BlockedPlayersView(friends: friends)
        case .room:
            RoomChatPage(friends: friends)
        case nil:
            ContentUnavailableView(ShellStrings.text("Choose a friend or a group"), systemImage: "bubble.left.and.bubble.right")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ShellPalette.background)
        }
    }

    private var doneButton: some View {
        Button(ShellStrings.text("Done")) { dismiss() }
            .accessibilityIdentifier("friends.done")
            .shellTarget("onl.friends.done", radius: ShellFocusTarget.capsule) { dismiss() }
    }
}
