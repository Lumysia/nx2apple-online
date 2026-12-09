import XCTest
@testable import OnlineKit

@MainActor final class RoomRestartTests: XCTestCase {
    private final class Rejoins: RoomOpener {
        var asked: [String] = []
        let answers: Bool

        init(answers: Bool) { self.answers = answers }

        func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool { false }

        func join(_ link: String, on p2p: P2PFriends) async -> Bool {
            asked.append(link)
            guard answers, let read = OnlineRoom.read(link) else { return false }
            p2p.room = OnlineRoom(titleID: read.titleID, code: read.code, hosting: false, players: 1)
            return true
        }

        func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool { false }
    }

    private let guest = OnlineRoom(titleID: "01008F6008C5E000", code: "EWE6-NEHA-GJ4C", hosting: false, players: 1)

    private func restarted(_ opener: Rejoins) -> P2PFriends {
        let p2p = P2PFriends(showing: nil)
        p2p.forgetKeptRoom()
        p2p.roomOpener = opener
        return p2p
    }

    override func setUp() async throws {
        OnlineLog.clear()
    }

    func testAGuestThatRestartsInARoomJoinsItAgain() async {
        let opener = Rejoins(answers: true)
        let p2p = restarted(opener)
        p2p.keep(guest)
        XCTAssertEqual(p2p.keptRoom, P2PFriends.KeptRoom(titleID: guest.titleID, code: guest.code, hosting: false))
        XCTAssertTrue(p2p.wantsRoom(titleID: guest.titleID), "the game started after a restart goes to the room it was in")

        await p2p.resumeRoom()

        XCTAssertEqual(opener.asked, [guest.link])
        XCTAssertEqual(p2p.room?.link, guest.link)
        await p2p.resumeRoom()
        XCTAssertEqual(opener.asked.count, 1, "a device in its room does not join it twice")
    }

    func testARoomThatDoesNotTakeTheDeviceBackIsForgotten() async {
        let opener = Rejoins(answers: false)
        let p2p = restarted(opener)
        p2p.keep(guest)

        await p2p.resumeRoom()

        XCTAssertEqual(opener.asked, [guest.link])
        XCTAssertNil(p2p.room)
        XCTAssertNil(p2p.keptRoom)
        XCTAssertFalse(p2p.wantsRoom(titleID: guest.titleID))
    }

    func testARoomLeftLongAgoIsNotJoinedAgain() async {
        let opener = Rejoins(answers: true)
        let p2p = restarted(opener)
        p2p.keep(guest, at: Date().addingTimeInterval(-P2PFriends.roomKeepFor - 1))

        await p2p.resumeRoom()

        XCTAssertTrue(opener.asked.isEmpty)
        XCTAssertNil(p2p.room)
        XCTAssertNil(p2p.keptRoom)
    }

    func testAHostedRoomWaitsForItsHostSideInsteadOfJoining() async {
        let opener = Rejoins(answers: true)
        let p2p = restarted(opener)
        var hosted = guest
        hosted.hosting = true
        p2p.keep(hosted)

        await p2p.resumeRoom()

        XCTAssertTrue(opener.asked.isEmpty, "a host never joins its own room as a guest")
        XCTAssertEqual(p2p.keptRoom?.hosting, true)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: the room hosted for 01008F6008C5E000 comes back") })
    }

    func testAMemberThatLeavesDropsOutOfEveryonesRoom() {
        let host = RoomMember(person: "selina", name: "Selina", host: true, connected: true, slot: 0)
        let guest = RoomMember(person: "livia", name: "Kawaii", host: false, connected: true, slot: 1)
        let room = self.guest.seated([host, guest], mine: 0)
        XCTAssertEqual(room.everyone.map(\.slot), [0, 1])
        XCTAssertEqual(room.players, 1)

        var away = guest
        away.connected = false
        let waiting = room.seated([host, away], mine: 0)
        XCTAssertEqual(waiting.members.map(\.connected), [false], "a dropped member keeps its place while it may come back")
        XCTAssertEqual(waiting.players, 0)

        let left = waiting.seated([host], mine: 0)
        XCTAssertTrue(left.members.isEmpty)
        XCTAssertEqual(left.everyone.map(\.slot), [0])
        XCTAssertEqual(left.players, 0)
    }
}
