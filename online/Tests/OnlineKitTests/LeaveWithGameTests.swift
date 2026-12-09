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

    func testTheGameIsToldTheNetworkIsGoneWithItsOwnHeader() throws {
        let bytes = VlanHeader.make(VlanHeader.offline, address: 0, port: 0, localPort: 0)
        let read = try XCTUnwrap(VlanHeader.read(bytes))
        XCTAssertEqual(read.kind, 4)
        XCTAssertEqual(bytes.count, VlanHeader.size)
        XCTAssertEqual(Set([VlanHeader.data, VlanHeader.connect, VlanHeader.hello, VlanHeader.log, VlanHeader.offline]).count, 5)
    }
}
