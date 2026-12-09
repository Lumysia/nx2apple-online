#if os(iOS)
@testable import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class RestartInRoomFlowTests: XCTestCase {
    private var window: UIWindow?
    private var restore: (() -> Void)?
    private var quitting: [String] = []

    override func tearDown() {
        restore?()
        restore = nil
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    private func runningGame() -> P2PFriends {
        let titles = RunningGames.titles
        let quit = RunningGames.quit
        restore = { RunningGames.titles = titles; RunningGames.quit = quit }
        RunningGames.titles = { ["0400C3F00006E000"] }
        RunningGames.quit = { [weak self] title in self?.quitting.append(title) }
        return P2PFriends.sample(hosting: false)
    }

    private func host<V: View>(_ view: V) -> OnlineFocusScopes {
        let scopes = OnlineFocusScopes()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1400))
        window.rootViewController = UIHostingController(rootView: view.environment(\.onlineFocus, OnlineFocusLink(scopes: scopes, handle: { _ in })))
        window.makeKeyAndVisible()
        self.window = window
        return scopes
    }

    private func waitUntil(_ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(20)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    private func asking(_ scopes: OnlineFocusScopes) -> Bool {
        scopes.fallback == "onl.restart.later" && Set(scopes.targets.map(\.id)).isSuperset(of: ["onl.restart.now", "onl.restart.later"])
    }

    private func ask() throws -> (P2PFriends, OnlineFocusScopes) {
        let p2p = runningGame()
        p2p.carryRunningGame()
        XCTAssertEqual(p2p.gameToRestartInRoom, "0400C3F00006E000")
        let scopes = host(RestartInRoomSheet(p2p: p2p) {})
        waitUntil { asking(scopes) }
        return (p2p, scopes)
    }

    func testFriendsAsksWhenTheRoomOffersARestartAndLaterGoesBack() throws {
        let p2p = runningGame()
        let scopes = host(OnlineFriendsView(friends: OnlineFriends(p2p: p2p)))
        waitUntil { scopes.fallback == "onl.friends.done" }
        withTransaction(\.disablesAnimations, true) { p2p.carryRunningGame() }
        waitUntil { asking(scopes) }
        XCTAssertTrue(asking(scopes), "\(scopes.fallback ?? "no scope"): \(scopes.targets.map(\.id).sorted())")
        let later = try XCTUnwrap(scopes.targets.first { $0.id == "onl.restart.later" })
        withTransaction(\.disablesAnimations, true) { later.activate() }
        waitUntil { scopes.fallback == "onl.friends.done" }
        XCTAssertEqual(scopes.fallback, "onl.friends.done")
        XCTAssertEqual(quitting, [])
    }

    func testRestartQuitsTheGameTheWayItsOwnQuitDoes() throws {
        let (p2p, scopes) = try ask()
        XCTAssertEqual(scopes.fallback, "onl.restart.later")
        try XCTUnwrap(scopes.targets.first { $0.id == "onl.restart.now" }, "\(scopes.targets.map(\.id))").activate()
        XCTAssertEqual(quitting, ["0400C3F00006E000"])
        XCTAssertNil(p2p.gameToRestartInRoom)
    }

    func testLaterLeavesTheGameRunningAndTheRoomDoesNotAskAgain() throws {
        let (p2p, scopes) = try ask()
        try XCTUnwrap(scopes.targets.first { $0.id == "onl.restart.later" }, "\(scopes.targets.map(\.id))").activate()
        XCTAssertEqual(quitting, [])
        XCTAssertNil(p2p.gameToRestartInRoom)
        p2p.carryRunningGame()
        XCTAssertNil(p2p.gameToRestartInRoom)
    }

    func testBackIsLater() throws {
        let (p2p, scopes) = try ask()
        XCTAssertTrue(scopes.back())
        XCTAssertEqual(quitting, [])
        XCTAssertNil(p2p.gameToRestartInRoom)
    }
}
#endif
