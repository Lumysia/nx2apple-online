import Foundation

extension OnlineRoom {
    /// The conversation id of the room's chat in the friends list, pinned at the top while the player is in a room.
    public static let chatConversation = "room"

    /// The person behind a line (by slot), or the name the line carries when the member has left.
    public func author(of line: RoomLine) -> String {
        everyone.first { $0.slot == line.slot }?.person ?? line.name
    }

    /// The room's lines as chat messages, so the room reads like any other conversation.
    public var chatMessages: [ChatMessage] {
        lines.map { line in
            ChatMessage(id: "room-\(code)-\(line.id)", seq: UInt64(max(line.id, 0)), author: author(of: line), mine: line.slot == me?.slot,
                        sent: line.sent, text: line.text)
        }
    }
}

/// Which room lines the player has seen, for the unread count on the room chat (in the sheet, on Play and in the friends
/// list). Kept for the session only: a room's chat lives as long as the room.
@MainActor
public final class RoomChatSeen: ObservableObject {
    public static let shared = RoomChatSeen()
    @Published public private(set) var seen: [String: Int] = [:]

    public init() {}

    public func read(_ room: OnlineRoom) {
        guard let last = room.lines.last?.id, seen[room.code] != last else { return }
        seen[room.code] = last
    }

    public func unreadCount(_ room: OnlineRoom) -> Int {
        let after = seen[room.code] ?? 0
        return room.lines.filter { $0.id > after && $0.slot != room.me?.slot }.count
    }

    public func unread(_ room: OnlineRoom) -> Bool { unreadCount(room) > 0 }
}

extension P2PFriends {
    public func roomChatUnread(_ seen: RoomChatSeen) -> Int { room.map(seen.unreadCount) ?? 0 }

    public func attentionCount(_ seen: RoomChatSeen) -> Int { list.requests.count + unreadMessages + roomChatUnread(seen) }
}
