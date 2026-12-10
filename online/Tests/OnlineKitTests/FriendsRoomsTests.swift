import XCTest
import BurrowKit
import BurrowModel
@testable import OnlineKit

@MainActor final class FriendsRoomsTests: XCTestCase {
    private struct JoinsLinks: RoomOpener {
        func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool { false }

        func join(_ link: String, on p2p: P2PFriends) async -> Bool {
            guard let read = OnlineRoom.read(link) else { return false }
            p2p.room = OnlineRoom(titleID: read.titleID, code: read.code, hosting: false, players: 2)
            return true
        }

        func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool { false }
    }

    private let scarlet = OnlineGameInfo(titleID: "0100A3D008C5C000", name: "Scarlet", version: "3.0.1",
                                         communicationIDs: ["0100A3D008C5C000", "01008F6008C5E000"])
    private let violet = "01008F6008C5E000"
    private let kart = "0400C3F00006E000"

    override func setUp() async throws {
        let scarlet = scarlet
        OnlineLibrary.lookup = { $0 == scarlet.titleID ? scarlet : nil }
    }

    override func tearDown() async throws {
        OnlineLibrary.lookup = { _ in nil }
    }

    private func link(_ titleID: String, _ code: String) -> String {
        OnlineRoom(titleID: titleID, code: code, hosting: true, players: 1).link
    }

    private func friend(_ name: String, playing titleID: String, game: String, room: String?) -> Person {
        Person(id: name.lowercased(), username: name,
               presence: OnlinePresence(status: .active, titleID: titleID, game: game, version: "3.0.1", room: room).burrow)
    }

    private func friends() -> P2PFriends {
        let p2p = P2PFriends(showing: nil, list: FriendList(friends: [
            friend("Mio", playing: violet, game: "Violet", room: link(violet, "K7P4-QX2M-9TDA")),
            friend("Sakura", playing: kart, game: "Kart", room: link(kart, "K7P4-QX2M-9TDA")),
            friend("Kai", playing: scarlet.titleID, game: "Scarlet", room: nil),
        ]))
        p2p.roomOpener = JoinsLinks()
        return p2p
    }

    func testFriendsRoomsListTheGameAndTheGamesThatPlayWithIt() {
        let rows = friends().rooms(.friends, titleID: scarlet.titleID)
        XCTAssertEqual(rows.map(\.host), ["Mio"], "a friend in another game's room, or in no room, is not listed")
        let mio = rows[0]
        XCTAssertEqual([mio.game, mio.version], ["Violet", "3.0.1"])
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: scarlet.titleID, theirs: mio.version), .same)
        XCTAssertTrue(mio.joinable)
        XCTAssertNil(mio.players)
    }

    func testTheListIsThePlayTogetherOffers() {
        let p2p = friends()
        XCTAssertEqual(p2p.rooms(.friends, titleID: scarlet.titleID).map(\.id), p2p.roomOffers(titleID: scarlet.titleID).map(\.link))
    }

    func testJoiningAFriendsRoomStartsTheGameInIt() async {
        let p2p = friends()
        let mio = p2p.rooms(.friends, titleID: scarlet.titleID)[0]
        var started: [OnlineRoom] = []
        let joined = await p2p.join(mio, titleID: scarlet.titleID) { started.append($0) }
        XCTAssertTrue(joined)
        XCTAssertEqual(started.map(\.code), ["K7P4-QX2M-9TDA"])
        XCTAssertTrue(p2p.rooms(.friends, titleID: scarlet.titleID).isEmpty, "the room the player is in is no longer offered")
    }

    func testPublicRoomsComeFromTheLobby() {
        let p2p = friends()
        p2p.lobby = [LobbyListing(id: "x", places: 4, free: 0, host: "Ren", game: "Scarlet", note: "Raid", version: "3.0.1")]
        let rows = p2p.rooms(.publicRooms, titleID: scarlet.titleID)
        XCTAssertEqual(rows.map(\.host), ["Ren"])
        XCTAssertEqual(rows[0].players, 4)
        XCTAssertTrue(rows[0].full)
        XCTAssertFalse(rows[0].joinable)
    }
}
