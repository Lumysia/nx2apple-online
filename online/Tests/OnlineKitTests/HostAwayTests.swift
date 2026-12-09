import XCTest
@testable import OnlineKit

@MainActor final class HostAwayTests: XCTestCase {
    private let titleID = "01008F6008C5E000"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        OnlineLog.clear()
    }

    private func guestRoom(hostConnected: Bool) -> OnlineRoom {
        let host = RoomMember(person: "selina", name: "Selina", host: true, connected: hostConnected, slot: 0)
        let me = RoomMember(person: "livia", name: "Kawaii", host: false, connected: true, slot: 1)
        return OnlineRoom(titleID: titleID, code: "EWE6-NEHA-GJ4C", hosting: false, players: 1).seated([host, me], mine: 1)
    }

    private func guest(hostConnected: Bool) -> P2PFriends {
        let p2p = P2PFriends(showing: nil)
        p2p.forgetKeptRoom()
        p2p.room = guestRoom(hostConnected: hostConnected).watchingHost(at: start)
        p2p.watchHost()
        return p2p
    }

    func testTheWindowStartsWhenTheHostDropsAndKeepsItsDeadline() {
        let present = guestRoom(hostConnected: true).watchingHost(at: start)
        XCTAssertNil(present.hostAwayUntil)
        let away = guestRoom(hostConnected: false).watchingHost(at: start)
        XCTAssertEqual(away.hostAwayUntil, start.addingTimeInterval(OnlineRoom.hostAwayWindow))
        XCTAssertEqual(away.watchingHost(at: start.addingTimeInterval(30)).hostAwayUntil, away.hostAwayUntil, "the time left counts down, it does not restart")
        var hosted = away
        hosted.hosting = true
        XCTAssertNil(hosted.watchingHost(at: start).hostAwayUntil, "the host never waits for itself")
    }

    func testAHostBackWithinTheWindowKeepsTheRoom() {
        let p2p = guest(hostConnected: false)
        XCTAssertNotNil(p2p.room?.hostAwayUntil)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: the host is away") })

        p2p.room = guestRoom(hostConnected: true).watchingHost(at: start.addingTimeInterval(60))
        p2p.watchHost()
        p2p.hostAwayEnded(at: start.addingTimeInterval(OnlineRoom.hostAwayWindow + 1))

        XCTAssertNotNil(p2p.room, "the host came back in time, so the room goes on")
        XCTAssertNil(p2p.room?.hostAwayUntil)
        XCTAssertNil(p2p.endedRoomTitle)
        XCTAssertTrue(OnlineLog.recent.contains("rooms: the host is back"))
    }

    func testTheRoomEndsForAGuestWhenTheWindowPasses() {
        let p2p = guest(hostConnected: false)
        p2p.hostAwayEnded(at: start.addingTimeInterval(OnlineRoom.hostAwayWindow - 1))
        XCTAssertNotNil(p2p.room, "not before the window is over")

        p2p.hostAwayEnded(at: start.addingTimeInterval(OnlineRoom.hostAwayWindow))

        XCTAssertNil(p2p.room)
        XCTAssertNil(p2p.keptRoom, "a guest does not join an ended room again")
        XCTAssertEqual(p2p.endedRoomTitle, titleID)
        XCTAssertEqual(p2p.notice, .roomClosed)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: the host did not come back within 120 s") })
    }

    func testAHostBackWithinTheWindowGetsItsRoomBackAndALateOneSeesItEnded() async {
        let p2p = P2PFriends(showing: nil)
        p2p.forgetKeptRoom()
        let hosted = OnlineRoom(titleID: titleID, code: "EWE6-NEHA-GJ4C", hosting: true, players: 1)

        p2p.keep(hosted, at: Date().addingTimeInterval(-OnlineRoom.hostAwayWindow + 30))
        XCTAssertTrue(p2p.keptRoomFresh)

        p2p.keep(hosted, at: Date().addingTimeInterval(-OnlineRoom.hostAwayWindow - 1))
        XCTAssertFalse(p2p.keptRoomFresh, "a host away longer than the window does not bring the room back")
        await p2p.resumeRoom()
        XCTAssertNil(p2p.keptRoom)
        XCTAssertEqual(p2p.endedRoomTitle, titleID, "the host sees the room ended, with a reopen")
        XCTAssertEqual(p2p.notice, .roomClosed)

        var guestKept = hosted
        guestKept.hosting = false
        p2p.keep(guestKept, at: Date().addingTimeInterval(-OnlineRoom.hostAwayWindow - 1))
        XCTAssertTrue(p2p.keptRoomFresh, "a guest's own restart keeps its longer memory")
    }
}
