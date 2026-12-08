import XCTest
@testable import OnlineKit

@MainActor final class RoomChatFeedTests: XCTestCase {
    func testOtherPlayersLinesCountUntilTheChatIsSeen() throws {
        var room = try XCTUnwrap(P2PFriends.sample(hosting: false).room)
        let seen = RoomChatSeen()
        XCTAssertEqual(seen.unreadCount(room), room.lines.filter { $0.slot != room.me?.slot }.count)
        seen.read(room)
        XCTAssertFalse(seen.unread(room))
        room.lines.append(RoomLine(id: 30, slot: 1, name: "Kaito", text: "go", sent: Date()))
        room.lines.append(RoomLine(id: 31, slot: 1, name: "Kaito", text: "gg", sent: Date()))
        XCTAssertEqual(seen.unreadCount(room), 2)
        if let me = room.me { room.lines.append(RoomLine(id: 32, slot: me.slot, name: "Me", text: "hi", sent: Date())) }
        XCTAssertEqual(seen.unreadCount(room), 2, "your own lines never count")
        seen.read(room)
        XCTAssertEqual(seen.unreadCount(room), 0)
    }

    func testLinesReadAsMessagesFromTheirMembers() throws {
        var room = try XCTUnwrap(P2PFriends.sample(hosting: false).room)
        let other = try XCTUnwrap(room.everyone.first { !room.isMe($0) })
        room.lines = [RoomLine(id: 1, slot: other.slot, name: "Kaito", text: "hi", sent: Date())]
        let message = try XCTUnwrap(room.chatMessages.first)
        XCTAssertEqual(message.author, other.person)
        XCTAssertFalse(message.mine)
        XCTAssertEqual(message.text, "hi")
    }
}
