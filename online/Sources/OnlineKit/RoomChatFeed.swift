import BurrowModel
import Foundation

extension OnlineRoom {
    public static let chatConversation = "room"

    public func author(of line: RoomLine) -> String {
        everyone.first { $0.slot == line.slot }?.person ?? line.name
    }

    public var chatMessages: [ChatMessage] {
        lines.map { line in
            ChatMessage(id: "room-\(code)-\(line.id)", seq: UInt64(max(line.id, 0)), author: author(of: line), mine: line.slot == me?.slot,
                        sent: line.sent, text: line.text)
        }
    }
}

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
