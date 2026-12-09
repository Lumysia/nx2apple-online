import XCTest
@testable import NXOnline
import BurrowModel
@testable import OnlineKit

@MainActor final class PlayTogetherStepTests: XCTestCase {
    private let game = "0400C3F00006E000"

    func testARoomJoinedElsewhereShowsAsTheRoom() throws {
        let p2p = P2PFriends.sample(hosting: nil)
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0400c3f00006e000"), .start)
        let joined = OnlineRoom(titleID: game, code: "K7P4-QX2M-9TDA", hosting: false, players: 2)
        p2p.room = joined
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0400c3f00006e000"), .inRoom(joined), "joined from Friends or a link")
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0100A3D008C5C000"), .start, "another game's sheet")
        p2p.room = nil
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: game), .start, "left from anywhere")
    }

    func testEveryEntryPointEndsInTheSameRoomTheSheetShows() async throws {
        let p2p = P2PFriends.sample(hosting: true)
        let room = try XCTUnwrap(p2p.room)
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: game), .inRoom(room), "opened from the sheet")
        await OnlineLinks.join(room.link, friends: p2p)
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: game), .inRoom(room), "its own link from Friends or chat keeps the room")
        let joinedFromSheet = await p2p.joinRoom(room.code, titleID: game.lowercased())
        XCTAssertTrue(joinedFromSheet)
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: game), .inRoom(room))
        p2p.leaveRoom()
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: game), .start, "closed from the overlay, Friends or the sheet")
    }

    func testTheSheetSeesAJoinRunningElsewhere() {
        let p2p = P2PFriends.sample(hosting: nil)
        XCTAssertFalse(p2p.roomBusy)
        p2p.roomActivity = .joining(titleID: game)
        XCTAssertTrue(p2p.roomBusy, "the sheet's Join and Open buttons wait while Friends joins")
        XCTAssertEqual(p2p.roomActivity.titleID, game)
        p2p.roomActivity = .idle
        XCTAssertFalse(p2p.roomBusy)
    }
}
