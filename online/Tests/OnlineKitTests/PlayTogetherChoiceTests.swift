import XCTest
@testable import OnlineKit

@MainActor final class PlayTogetherChoiceTests: XCTestCase {
    private struct OpensRoom: RoomOpener {
        func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool {
            p2p.room = OnlineRoom(titleID: opening.titleID.uppercased(), code: "K7P4-QX2M-9TDA", hosting: true, players: 1)
            return true
        }

        func join(_ link: String, on p2p: P2PFriends) async -> Bool { false }

        func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool { false }
    }

    override func tearDown() async throws {
        OnlineLibrary.all = { [] }
        OnlineLinks.play = nil
    }

    func testAOneToOneChatOpensARoomForAGameStartsItAndHasTheInviteReady() async throws {
        let scarlet = OnlineGameInfo(titleID: "0100A3D008C5C000", name: "Scarlet")
        OnlineLibrary.all = { [scarlet] }
        var started: [String] = []
        OnlineLinks.play = { started.append($0) }
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.roomOpener = OpensRoom()
        XCTAssertEqual(p2p.playTogetherChoices, [.host(scarlet)], "out of rooms: a room per game, in a chat with one friend too")
        await p2p.playTogether(.host(scarlet), in: "mio")
        let room = try XCTUnwrap(p2p.room)
        XCTAssertEqual(started, ["0100A3D008C5C000"], "the opened room's game starts")
        XCTAssertEqual(p2p.playTogetherChoices, [.invite(room)], "in the room: the chat offers the invite")
        let invite = try XCTUnwrap(p2p.invite(to: room))
        XCTAssertEqual(RoomInvite.read(invite.text)?.link, room.link, "the invite card the chat gets names this room")
    }
}
