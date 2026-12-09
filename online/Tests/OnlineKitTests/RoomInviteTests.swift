import XCTest
import BurrowKit
import BurrowModel
@testable import OnlineKit

@MainActor final class RoomInviteTests: XCTestCase {
    private let game = "0400C3F00006E000"
    private let code = "K7P4-QX2M-9TDA"

    private func invite(players: Int = 1, ended: Bool = false) -> RoomInvite {
        RoomInvite(titleID: game, code: code, game: OnlinePresence(status: .active, titleID: game, game: "Kart & Friends", version: "1.2.0", communicationIDs: ["0400C3F00006E000"]),
                   host: "sakura", hostName: "Sakura", players: players, ended: ended)
    }

    private func friends() -> P2PFriends {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("invites-\(UUID().uuidString)")
        return P2PFriends(folder: folder, defaults: TestDefaults.make("invites"))
    }

    func testAnInviteCarriesItsRoomAndGameAndStillReadsAsALink() throws {
        let sent = invite(players: 3)
        let read = try XCTUnwrap(RoomInvite.read(sent.text))
        XCTAssertEqual(read, sent)
        XCTAssertEqual(read.game.game, "Kart & Friends", "a name with & and spaces survives")
        XCTAssertEqual(OnlineRoom.read(sent.text)?.code, code, "a pasted invite still opens the room")
        XCTAssertEqual(RoomInvite.read("Come play with me: \(sent.link)")?.link, sent.link, "an invite from before reads too")
        XCTAssertNil(RoomInvite.read("no room here"))
    }

    private func hosting(_ status: Person.Status = .active, room: String? = nil) -> P2PFriends {
        let sakura = Person(id: "sakura", username: "Sakura", presence: OnlinePresence(status: status, titleID: game, room: room ?? invite().link).burrow)
        return P2PFriends(showing: nil, list: FriendList(friends: [sakura]))
    }

    func testTheCardSaysOpenJoinedOrEnded() {
        let p2p = friends()
        XCTAssertEqual(hosting().state(of: invite(players: 2)), .open(players: 2))
        XCTAssertEqual(p2p.state(of: invite(ended: true)), .ended)
        p2p.room = OnlineRoom(titleID: game, code: code, hosting: false, players: 1)
        XCTAssertEqual(p2p.state(of: invite(ended: true)), .joined, "the player is in it")
    }

    func testAnInviteFromBeforeIsOpenOnlyWhileSomeoneOffersItsRoom() throws {
        let link = invite().link
        let old = try XCTUnwrap(RoomInvite.read("Come play with me: \(link)"))
        let hosting = Person(id: "mio", username: "Mio", presence: OnlinePresence(status: .active, titleID: game, room: link).burrow)
        XCTAssertEqual(P2PFriends(showing: nil, list: FriendList(friends: [hosting])).state(of: old), .open(players: 0))
        XCTAssertEqual(P2PFriends(showing: nil, list: FriendList(friends: [Person(id: "mio", username: "Mio", presence: .online)])).state(of: old), .ended)
    }

    func testTheSendersInvitesFollowTheRoomUntilItEnds() throws {
        let p2p = friends()
        p2p.sentInvites = [SentInvite(conversation: "mio", id: "0102", text: invite(players: 0).text)]
        var room = OnlineRoom(titleID: game, code: code, hosting: true, players: 0)
        p2p.room = room
        room.members = [RoomMember(person: "mio", name: "Mio", host: false, connected: true, slot: 1),
                        RoomMember(person: "kai", name: "Kai", host: false, connected: true, slot: 2)]
        p2p.room = room
        let updated = try XCTUnwrap(p2p.sentInvites.first.flatMap { RoomInvite.read($0.text) })
        XCTAssertEqual(updated.players, 2, "a friend who got the invite sees who is in")
        XCTAssertEqual(p2p.state(of: updated), .joined)
        p2p.leaveRoom()
        XCTAssertTrue(p2p.sentInvites.isEmpty, "the host closed it: its invites were turned to ended and are done")
        var ended = updated
        ended.ended = true
        XCTAssertEqual(friends().state(of: try XCTUnwrap(RoomInvite.read(ended.text))), .ended, "what a friend's card shows after the edit")
    }

    func testAGuestWhoLeavesStopsFollowingWithoutEndingTheRoom() {
        let p2p = friends()
        p2p.sentInvites = [SentInvite(conversation: "mio", id: "0102", text: invite().text)]
        p2p.room = OnlineRoom(titleID: game, code: code, hosting: false, players: 1)
        p2p.leaveRoom()
        XCTAssertTrue(p2p.sentInvites.isEmpty)
        XCTAssertEqual(hosting().state(of: invite()), .open(players: 1), "the room goes on for the others")
    }

    func testARoomIsLiveOnlyWhileItsHostIsOnlineAndOffersThatRoom() {
        XCTAssertEqual(friends().state(of: invite(players: 2)), .ended, "nobody offers it: the host's app ended without editing the invite")
        XCTAssertEqual(hosting(.offline).state(of: invite(players: 2)), .ended, "a host gone offline keeps no room open")
        let other = OnlineRoom(titleID: game, code: "ZZZZ-ZZZZ-ZZZZ", hosting: true, players: 1).link
        XCTAssertEqual(hosting(room: other).state(of: invite()), .ended, "the host now offers another room")
        let mio = Person(id: "mio", username: "Mio", presence: OnlinePresence(status: .active, titleID: game, room: invite().link).burrow)
        XCTAssertEqual(P2PFriends(showing: nil, list: FriendList(friends: [mio])).state(of: invite()), .ended, "only the invite's host keeps it open")
    }

    func testAFriendOnAnotherWireVersionIsShownAsNeedingTheUpdateNotAsJoinable() {
        var host = Person(id: "sakura", username: "Sakura", presence: OnlinePresence(status: .active, titleID: game, room: invite().link).burrow)
        host.compat = .theyNeedUpdate
        let p2p = P2PFriends(showing: nil, list: FriendList(friends: [host]))
        XCTAssertEqual(p2p.state(of: invite(players: 2)), .update(.theyNeedUpdate), "the card says who needs to update, no dead Join")
        XCTAssertEqual(p2p.roomOffers(titleID: game).map(\.joinable), [false])
        host.compat = .compatible
        let current = P2PFriends(showing: nil, list: FriendList(friends: [host]))
        XCTAssertEqual(current.state(of: invite(players: 2)), .open(players: 2))
        XCTAssertEqual(current.roomOffers(titleID: game).map(\.joinable), [true])
    }
}
