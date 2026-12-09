#if os(iOS)
import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class LeaveWithGameFlowTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    private func leave(running: [String]) throws -> P2PFriends {
        let titles = RunningGames.titles
        defer { RunningGames.titles = titles }
        let p2p = P2PFriends.sample(hosting: true)
        let room = try XCTUnwrap(p2p.room)
        RunningGames.titles = { running.isEmpty ? [] : [room.titleID] }
        let scopes = OnlineFocusScopes()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 800))
        window.rootViewController = UIHostingController(rootView: NavigationStack { Form { RoomLeaveButton(room: room, p2p: p2p) } }
            .onlineSheet("onl.room.leave")
            .environment(\.onlineFocus, OnlineFocusLink(scopes: scopes, handle: { _ in })))
        window.makeKeyAndVisible()
        self.window = window
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        try XCTUnwrap(scopes.targets.first { $0.id == "onl.room.leave" }, "\(scopes.targets.map(\.id))").activate()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        return p2p
    }

    func testARoomWithNoGameRunningClosesAtOnce() throws {
        XCTAssertNil(try leave(running: []).room)
    }

    func testARoomWhoseGameRunsAsksBeforeTheGameIsTouched() throws {
        let p2p = try leave(running: ["the room's game"])
        XCTAssertNotNil(p2p.room, "the player chooses: quit the game or keep playing offline")
    }
}
#endif
