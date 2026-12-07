import XCTest
@testable import NXOnline
import NextendoKit

@MainActor final class RoomChatTests: XCTestCase {
    func testTheDotShowsForOtherPlayersLinesUntilTheChatIsSeen() throws {
        var room = try XCTUnwrap(P2PFriends.sample(hosting: false).room)
        let seen = RoomChatSeen()
        XCTAssertFalse(seen.unread(room), "the last line is this player's own")
        room.lines.append(RoomLine(id: 3, slot: 1, name: "Kaito", text: "go", sent: Date()))
        XCTAssertTrue(seen.unread(room))
        seen.read(room)
        XCTAssertFalse(seen.unread(room))
        room.lines.append(RoomLine(id: 4, slot: 1, name: "Kaito", text: "gg", sent: Date()))
        XCTAssertTrue(seen.unread(room))
    }
}
