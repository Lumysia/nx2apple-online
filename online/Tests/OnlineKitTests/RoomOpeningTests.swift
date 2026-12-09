import XCTest
@testable import OnlineKit

@MainActor final class RoomOpeningTests: XCTestCase {
    private struct OpensRoom: RoomOpener {
        var titleID: String? = nil
        func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool {
            p2p.room = OnlineRoom(titleID: (titleID ?? opening.titleID).uppercased(), code: opening.isPublic ? "" : "K7P4", hosting: true, players: 1)
            return true
        }

        func join(_ link: String, on p2p: P2PFriends) async -> Bool { false }

        func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool { false }
    }

    func testAnOpenedRoomStartsItsGame() async {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.roomOpener = OpensRoom()
        var played: OnlineRoom?
        let opened = await p2p.openRoom(RoomOpening(titleID: "0100a3d008c5c000", game: "Scarlet")) { played = $0 }
        XCTAssertTrue(opened)
        XCTAssertEqual(played?.titleID, "0100A3D008C5C000")
        XCTAssertEqual(played, p2p.room, "the game starts in the room that opened")
    }

    func testARoomForAnotherGameDoesNotStartThisOne() async {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.roomOpener = OpensRoom(titleID: "0400C3F00006E000")
        var played: OnlineRoom?
        let opened = await p2p.openRoom(RoomOpening(titleID: "0100A3D008C5C000", game: "Scarlet")) { played = $0 }
        XCTAssertFalse(opened)
        XCTAssertNil(played)
    }

    func testTheGameStartsOnlyWhenTheRoomOpened() async {
        let p2p = P2PFriends.sample(hosting: nil)
        var played: OnlineRoom?
        let opened = await p2p.openRoom(RoomOpening(titleID: "0100A3D008C5C000", game: "Scarlet")) { played = $0 }
        XCTAssertFalse(opened, "no Burrow here: the room cannot open")
        XCTAssertNil(played, "a room that did not open never starts the game")
    }
}
