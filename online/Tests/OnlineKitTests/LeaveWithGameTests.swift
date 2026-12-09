import XCTest
@testable import OnlineKit

@MainActor final class LeaveWithGameTests: XCTestCase {
    private var running: [String] = []
    private var quit: [String] = []

    override func setUp() async throws {
        running = []
        quit = []
        RunningGames.titles = { [unowned self] in running }
        RunningGames.quit = { [unowned self] title in quit.append(title); running.removeAll { $0 == title } }
    }

    override func tearDown() async throws {
        RunningGames.titles = { [] }
        RunningGames.quit = { _ in }
    }

    func testLeavingWithTheGameRunningAndQuittingEndsTheGameAndTheRoom() {
        let p2p = P2PFriends.sample(hosting: false)
        running = ["0400C3F00006E000"]
        XCTAssertEqual(p2p.gameInRoom, "0400C3F00006E000", "the room's game runs: leaving asks first")
        p2p.leaveRoom(.quit)
        XCTAssertEqual(quit, ["0400C3F00006E000"])
        XCTAssertNil(p2p.room)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: leaving the room and quitting 0400C3F00006E000") })
    }

    func testLeavingWithTheGameRunningAndPlayingOnKeepsTheGame() {
        let p2p = P2PFriends.sample(hosting: true)
        running = ["0400C3F00006E000"]
        p2p.leaveRoom(.keepPlayingOffline)
        XCTAssertEqual(quit, [], "the game is never quit when the player keeps playing")
        XCTAssertEqual(running, ["0400C3F00006E000"])
        XCTAssertNil(p2p.room)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: leaving the room, 0400C3F00006E000 plays on offline") })
    }

    func testOnlyTheRoomsOwnGameMakesLeavingAsk() {
        let p2p = P2PFriends.sample(hosting: false)
        running = ["0100A3D008C5C000"]
        XCTAssertNil(p2p.gameInRoom, "another game running is not the room's game")
        p2p.leaveRoom(.quit)
        XCTAssertEqual(quit, [], "a game that is not the room's is left alone")
        XCTAssertNil(p2p.room)
        running = ["0400C3F00006E000"]
        XCTAssertNil(p2p.gameInRoom, "out of a room nothing asks")
    }

    func testTheGameIsToldItsNetworkInOneMessage() throws {
        let room = try XCTUnwrap(VlanHeader.read(VlanHeader.network(address: VlanAddress.of(slot: 2), relay: 50000)))
        XCTAssertEqual(room.kind, 4)
        XCTAssertEqual(room.address, 0x0A0D_0003, "the game's own address on the room's network")
        XCTAssertEqual(room.port, 50000, "the bridge that relays for it from now on")
        XCTAssertEqual(room.localPort, 16, "the prefix of the room's network")
        let none = VlanHeader.network(address: 0, relay: 50000)
        XCTAssertEqual(none, VlanHeader.make(4, address: 0, port: 0, localPort: 0), "no network is the all-zero message")
        XCTAssertEqual(none.count, VlanHeader.size)
        XCTAssertEqual(Set([VlanHeader.data, VlanHeader.connect, VlanHeader.hello, VlanHeader.log, VlanHeader.network]).count, 5)
    }

    func testAGameStartedOfflineCannotBeMovedOntoARoom() {
        let p2p = P2PFriends.sample(hosting: false)
        running = ["0400C3F00006E000"]
        XCTAssertFalse(p2p.setGameNetwork(.room))
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: game network: 0400C3F00006E000 was started without a room, it needs a restart") })
    }

    func testOnlyTheRoomsGameIsMoved() {
        let p2p = P2PFriends.sample(hosting: false)
        p2p.gameInbox = 4000
        running = ["0100A3D008C5C000"]
        XCTAssertFalse(p2p.setGameNetwork(.offline), "another game running is not the room's game")
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: game network: no game of this room runs") })
    }

    func testAGameLeftPlayingKeepsItsInboxForTheNextRoomAndAQuitOneForgetsIt() {
        let kept = P2PFriends.sample(hosting: false)
        kept.gameInbox = 4000
        running = ["0400C3F00006E000"]
        kept.leaveRoom(.keepPlayingOffline)
        XCTAssertEqual(kept.gameInbox, 4000, "joining the game's next room moves it there without a restart")
        let quitting = P2PFriends.sample(hosting: false)
        quitting.gameInbox = 4000
        running = ["0400C3F00006E000"]
        quitting.leaveRoom(.quit)
        XCTAssertEqual(quitting.gameInbox, 0, "a quit game has no inbox left")
    }
}
