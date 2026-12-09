import BurrowModel
import OnlineKit
import SwiftUI

struct FriendsListView: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @Binding var selection: FriendsRoute?
    let close: () -> Void
    @State private var makingGroup = false

    init(friends: OnlineFriends, selection: Binding<FriendsRoute?>, close: @escaping () -> Void) {
        self.friends = friends
        p2p = friends.p2p
        _selection = selection
        self.close = close
    }

    var body: some View {
        let directory = p2p.directory
        List(selection: $selection) {
            if let room = p2p.room { RoomChatListRow(room: room, selection: $selection, p2p: p2p) }
            if let saved = p2p.savedMessages { savedSection(saved) }
            addFriendSection(empty: directory.online.isEmpty && directory.offline.isEmpty)
            if !directory.requests.isEmpty { requestsSection(directory.requests) }
            if !directory.online.isEmpty { friendsSection(ShellStrings.text("Online"), directory.online) }
            if !directory.offline.isEmpty { friendsSection(ShellStrings.text("Offline"), directory.offline) }
            if !friends.strangers().isEmpty { othersSection }
            groupsSection(directory.groups)
            if !friends.blocked.isEmpty { blockedSection }
        }
        .onlineList()
        .onlineTitle(ShellStrings.text("Friends"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) { OnlineSettingsButton() }
            ToolbarItem(placement: .confirmationAction) {
                Button(ShellStrings.text("Done"), action: close)
                    .accessibilityIdentifier("friends.done")
                    .shellTarget("onl.friends.done", radius: ShellFocusTarget.capsule, action: close)
            }
        }
        .refreshable { await friends.reload() }
        .task {
            await friends.reload()
            await p2p.loadConversations()
            await p2p.loadGroups()
        }
        .sheet(isPresented: $makingGroup) {
            NewGroupSheet(friends: friends) { selection = .conversation($0.conversation) }
        }
    }

    private func addFriendSection(empty: Bool) -> some View {
        Section {
            NavigationLink(value: FriendsRoute.addFriend) {
                SettingsLinkRow(title: ShellStrings.text("Add a friend"), symbol: "person.badge.plus")
            }
            .onlineRow(selected: selection == .addFriend)
            .accessibilityIdentifier("friends.add")
            .shellTarget("onl.friends.add") { selection = .addFriend }
        } footer: {
            if empty { Text(ShellStrings.text("No friends yet. Add one with their invite link.")) }
        }
    }

    private func requestsSection(_ requests: [Person]) -> some View {
        Section(ShellStrings.text("Friend requests")) {
            ForEach(requests) { player in
                FriendLine(player: player, detail: ShellStrings.text("Wants to be friends"), detailLines: 2, friends: friends) {
                    ViewThatFits(in: .horizontal) {
                        RequestButtons(player: player, friends: friends, iconOnly: false)
                        RequestButtons(player: player, friends: friends, iconOnly: true)
                    }
                }
                .onlineRow()
            }
        }
    }

    private func friendsSection(_ title: String, _ players: [Person]) -> some View {
        Section {
            ForEach(players) { player in
                let person = player.id
                NavigationLink(value: FriendsRoute.conversation(person)) {
                    FriendRow(player: player, friends: friends, unread: p2p.unread(from: person))
                }
                .contextMenu {
                    Button { selection = .profile(person) } label: { Label(ShellStrings.text("Profile"), systemImage: "person.crop.circle") }
                }
                .onlineRow(selected: selection == .conversation(person) || selection == .profile(person))
                .accessibilityIdentifier("friends.friend.\(player.id)")
                .shellTarget("onl.friends.friend.\(player.id)") { selection = .conversation(person) }
            }
        } header: {
            CountedHeader(title: title, count: players.count)
        }
    }

    private func savedSection(_ id: String) -> some View {
        let last = p2p.chatList.first { $0.person == id }?.last
        return Section {
            NavigationLink(value: FriendsRoute.conversation(id)) {
                HStack(spacing: 12) {
                    FriendPicture(player: friends.person(id), friends: friends, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ShellStrings.text("Saved messages")).lineLimit(1)
                        Text(last.map { $0.text.isEmpty ? ShellStrings.text("File") : $0.text }
                             ?? ShellStrings.text("Notes and files for yourself, on all your devices."))
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .onlineRow(selected: selection == .conversation(id))
            .accessibilityIdentifier("friends.saved")
            .shellTarget("onl.friends.saved") { selection = .conversation(id) }
        }
    }

    private var othersSection: some View {
        Section(ShellStrings.text("Other chats")) {
            ForEach(friends.strangers()) { chat in
                let player = friends.person(chat.person)
                NavigationLink(value: FriendsRoute.conversation(chat.person)) {
                    HStack(spacing: 12) {
                        FriendPicture(player: player, friends: friends, size: 44)
                        Text(player?.displayName ?? ShellStrings.text("Someone")).font(.body.weight(chat.unread > 0 ? .semibold : .regular)).lineLimit(1)
                        Spacer(minLength: 8)
                        CountBadge(count: chat.unread)
                    }
                }
                .onlineRow(selected: selection == .conversation(chat.person))
                .accessibilityIdentifier("friends.other.\(chat.person)")
                .shellTarget("onl.friends.other.\(chat.person)") { selection = .conversation(chat.person) }
            }
        }
    }

    private func groupsSection(_ groups: [ChatGroup]) -> some View {
        Section {
            ForEach(groups) { group in
                NavigationLink(value: FriendsRoute.conversation(group.conversation)) {
                    GroupRow(group: group, unread: p2p.unread(from: group.conversation))
                }
                .onlineRow(selected: selection == .conversation(group.conversation))
                .accessibilityIdentifier("friends.group.\(group.id)")
                .shellTarget("onl.friends.group.\(group.id)") { selection = .conversation(group.conversation) }
            }
            Button { makingGroup = true } label: {
                Label(ShellStrings.text("New group"), systemImage: "plus").labelStyle(SettingsRowLabelStyle())
            }
            .onlineRow()
            .accessibilityIdentifier("friends.group.new")
            .shellTarget("onl.friends.group.new") { makingGroup = true }
        } header: {
            CountedHeader(title: ShellStrings.text("Groups"), count: groups.count)
        }
    }

    private var blockedSection: some View {
        Section {
            NavigationLink(value: FriendsRoute.blocked) {
                SettingsLinkRow(title: ShellStrings.text("Blocked players"), symbol: "nosign", value: String(friends.blocked.count))
            }
            .onlineRow(selected: selection == .blocked)
            .accessibilityIdentifier("friends.blocked")
            .shellTarget("onl.friends.blocked") { selection = .blocked }
        }
    }
}
