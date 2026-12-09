import XCTest
@testable import NXOnline
@testable import OnlineKit

@MainActor final class RestartInRoomFlowTests: XCTestCase {
    private var running: [String] = []
    private var quit: [String] = []
    private var started: [String] = []

    override func setUp() async throws {
        running = []
        quit = []
        started = []
        RunningGames.titles = { [unowned self] in running }
        RunningGames.quit = { [unowned self] title in quit.append(title); running.removeAll { $0 == title } }
        OnlineLinks.play = { [unowned self] title in started.append(title) }
    }

    override func tearDown() async throws {
        RunningGames.titles = { [] }
        RunningGames.quit = { _ in }
        OnlineLinks.play = nil
    }

    func testJoiningWhileAGameStartedOfflineRunsAsksOnceAndRestartStartsItInTheRoom() async throws {
        let p2p = P2PFriends.sample(hosting: false)
        let title = try XCTUnwrap(p2p.room?.titleID)
        let prompt = RestartInRoomPrompt(p2p: p2p)
        running = [title]
        p2p.carryRunningGame()
        XCTAssertTrue(prompt.asking.wrappedValue, "the game was started offline: the Mac asks to restart it in the room")
        p2p.restartGameInRoom()
        XCTAssertFalse(prompt.asking.wrappedValue)
        let deadline = Date().addingTimeInterval(5)
        while started.isEmpty, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertEqual(quit, [title], "Restart quits the game the way its own quit does")
        XCTAssertEqual(started, [title], "then starts it again in the room")
    }

    func testLaterKeepsTheGameAndThisRoomDoesNotAskAgain() throws {
        let p2p = P2PFriends.sample(hosting: true)
        let title = try XCTUnwrap(p2p.room?.titleID)
        let prompt = RestartInRoomPrompt(p2p: p2p)
        running = [title]
        p2p.carryRunningGame()
        XCTAssertTrue(prompt.asking.wrappedValue)
        p2p.restartLater()
        XCTAssertFalse(prompt.asking.wrappedValue)
        p2p.carryRunningGame()
        XCTAssertFalse(prompt.asking.wrappedValue, "Later is the answer for this room")
        XCTAssertEqual(quit, [])
        XCTAssertEqual(running, [title])
    }
}
