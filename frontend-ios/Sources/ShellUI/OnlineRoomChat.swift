import BurrowModel
import OnlineKit
import SwiftUI

@MainActor final class FriendsOpener {
    static let shared = FriendsOpener()
    private var pending: FriendsRoute?

    func take() -> FriendsRoute? {
        defer { pending = nil }
        return pending
    }

    func open(_ route: FriendsRoute) {
        #if os(iOS)
        if InGameOnline.shared.inGame {
            InGameOnline.shared.openPanel(route: route)
            return
        }
        #endif
        pending = route
        NotificationCenter.default.post(name: Notification.Name("io.github.lumysia.nx2apple-online.openFriendsTab"), object: nil)
    }
}

enum RoomChatPreview {
    static func text(_ room: OnlineRoom) -> String {
        guard let line = room.lines.last else { return ShellStrings.text("No messages yet. Say hi to the room.") }
        let mine = line.slot == room.me?.slot
        return "\(mine ? ShellStrings.text("You") : (line.name.isEmpty ? "…" : line.name)): \(line.text)"
    }
}

struct RoomChatListRow: View {
    let room: OnlineRoom
    @Binding var selection: FriendsRoute?
    @ObservedObject var p2p: P2PFriends
    @ObservedObject private var seen = RoomChatSeen.shared

    var body: some View {
        Section {
            NavigationLink(value: FriendsRoute.room) {
                HStack(spacing: 12) {
                    Image(systemName: "gamecontroller.fill").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background(ShellPalette.cream, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ShellStrings.text("Room chat")).font(.body.weight(seen.unread(room) ? .semibold : .regular)).lineLimit(1)
                        Text(verbatim: RoomChatPreview.text(room)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    CountBadge(count: seen.unreadCount(room))
                }
            }
            .accessibilityIdentifier("friends.room")
            .shellTarget("onl.friends.room") { selection = .room }
            HStack(spacing: -6) {
                ForEach(room.everyone) { member in
                    FriendPicture(player: p2p.person(for: member), friends: .shared, size: 26)
                        .opacity(member.connected ? 1 : 0.5)
                }
                Spacer(minLength: 12)
                RoomLeaveButton(room: room, p2p: p2p)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("friends.room.members")
        } header: {
            Text(OnlineLibrary.owned(for: room.titleID)?.name ?? room.titleID)
        }
    }
}

struct RoomChatRow: View {
    let room: OnlineRoom
    @ObservedObject private var seen = RoomChatSeen.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: "bubble.left.and.bubble.right.fill").foregroundStyle(ShellPalette.cream)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ShellStrings.text("Room chat")).foregroundStyle(.primary)
                    Text(verbatim: RoomChatPreview.text(room)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                CountBadge(count: seen.unreadCount(room))
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("room.chat")
        .shellTarget("onl.room.chat", action: open)
    }

    private func open() {
        #if os(iOS)
        if InGameOnline.shared.inGame {
            FriendsOpener.shared.open(.room)
            return
        }
        #endif
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            FriendsOpener.shared.open(.room)
        }
    }
}

struct RoomChatPage: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var seen = RoomChatSeen.shared

    init(friends: OnlineFriends) {
        self.friends = friends
        p2p = friends.p2p
    }

    var body: some View {
        Group {
            if let room = p2p.room {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            if room.lines.isEmpty {
                                Text(ShellStrings.text("No messages yet. Say hi to the room.")).foregroundStyle(.secondary).padding(.top, 40)
                            }
                            ForEach(room.chatMessages) { message in
                                ChatBubble(message: message, author: author(of: message, in: room), showsAuthor: !message.mine,
                                           conversation: OnlineRoom.chatConversation, friends: friends, p2p: p2p,
                                           actions: ChatMessageActions(canDelete: false), open: { _ in })
                                    .id(message.id)
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: room.lines.last?.id) { _, _ in
                        seen.read(room)
                        if let last = room.chatMessages.last?.id { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last, anchor: .bottom) } }
                    }
                }
                .safeAreaInset(edge: .bottom) { RoomSayField(room: room, p2p: p2p).padding(.horizontal, 12).padding(.bottom, 8) }
                .onAppear { seen.read(room) }
            } else {
                ContentUnavailableView(ShellStrings.text("Room chat"), systemImage: "bubble.left.and.bubble.right")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ShellPalette.background)
        .onlineTitle(ShellStrings.text("Room chat"))
    }

    private func author(of message: ChatMessage, in room: OnlineRoom) -> Person? {
        room.everyone.first { $0.person == message.author }.map { p2p.person(for: $0) } ?? friends.person(message.author)
    }
}
