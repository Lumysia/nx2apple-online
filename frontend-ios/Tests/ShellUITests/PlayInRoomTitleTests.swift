import OnlineKit
import XCTest
@testable import ShellUI

@MainActor final class PlayInRoomTitleTests: XCTestCase {
    func testPlayReadsInRoomWithTheCountWhileThisDeviceIsInTheGamesRoom() throws {
        let p2p = P2PFriends.sample(hosting: true)
        let room = try XCTUnwrap(p2p.room)
        let kart = GameTile(id: room.titleID, title: "Mario Kart World")
        XCTAssertEqual(OnlinePlayStart.title(kart, p2p: p2p), ShellStrings.text("In room · \(String(room.everyone.count))"))
        XCTAssertEqual(OnlinePlayStart.title(GameTile(id: "0100A3D008C5C000", title: "Animal Crossing"), p2p: p2p), GameState.playable.actionTitle)
        XCTAssertEqual(OnlinePlayStart.title(kart, p2p: P2PFriends.sample(hosting: nil)), GameState.playable.actionTitle)
        XCTAssertEqual(OnlinePlayStart.title(GameTile(id: room.titleID, title: "Mario Kart World", state: .needsGameData), p2p: p2p),
                       GameState.needsGameData.actionTitle)
    }
}
