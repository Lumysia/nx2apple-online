import XCTest
@testable import NXOnline
import OnlineKit

@MainActor final class PlayTogetherStepTests: XCTestCase {
    func testARoomJoinedElsewhereShowsAsTheRoom() throws {
        let p2p = P2PFriends.sample(hosting: nil)
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0400c3f00006e000"), .start)
        let joined = OnlineRoom(titleID: "0400C3F00006E000", code: "K7P4-QX2M-9TDA", hosting: false, players: 2)
        p2p.room = joined
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0400c3f00006e000"), .inRoom(joined), "joined from Friends or a link")
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0100A3D008C5C000"), .start, "another game's sheet")
        p2p.room = nil
        XCTAssertEqual(PlayTogetherStep.of(p2p, titleID: "0400C3F00006E000"), .start, "left from anywhere")
    }
}
