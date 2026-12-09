import XCTest
@testable import OnlineKit

@MainActor final class RoomOpeningTests: XCTestCase {
    func testTheGameStartsOnlyWhenTheRoomOpened() async {
        let p2p = P2PFriends.sample(hosting: nil)
        var played: OnlineRoom?
        let opened = await p2p.openRoom(RoomOpening(titleID: "0100A3D008C5C000", game: "Scarlet")) { played = $0 }
        XCTAssertFalse(opened, "no Burrow here: the room cannot open")
        XCTAssertNil(played, "a room that did not open never starts the game")
    }
}
