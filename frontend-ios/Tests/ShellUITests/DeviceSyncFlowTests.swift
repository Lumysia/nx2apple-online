#if os(iOS)
@testable import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class DeviceSyncFlowTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.rootViewController?.dismiss(animated: false)
        window?.isHidden = true
        window = nil
        super.tearDown()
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

    private func syncShown(_ scopes: OnlineFocusScopes) -> Bool {
        scopes.fallback == "onl.sync.continue" && scopes.targets.contains { $0.id == "onl.sync.continue" }
    }

    func testEveryStateOffersToGoOnAndGoingOnEndsTheSync() throws {
        for state in [DeviceSync.waiting(messages: 12, chats: 3), .syncing(received: 120, expected: 480, fraction: 0.25), .unreachable] {
            let p2p = P2PFriends.sample(hosting: nil)
            p2p.deviceSync = state
            var closed = false
            let scopes = host(DeviceSyncCover(p2p: p2p) { closed = true })
            waitUntil { syncShown(scopes) }
            XCTAssertTrue(scopes.back(), "\(state)")
            XCTAssertEqual(p2p.deviceSync, state, "back does not skip the sync")
            XCTAssertFalse(closed, "\(state)")
            try XCTUnwrap(scopes.targets.first { $0.id == "onl.sync.continue" }, "\(state): \(scopes.targets.map(\.id))").activate()
            XCTAssertNil(p2p.deviceSync, "\(state)")
            XCTAssertTrue(closed, "\(state)")
            window?.isHidden = true
        }
    }

    func testALinkedDeviceShowsTheSyncOverFriendsUntilThePlayerGoesOn() throws {
        let p2p = P2PFriends.sample(hosting: nil)
        let scopes = host(OnlineFriendsView(friends: OnlineFriends(p2p: p2p)))
        waitUntil { scopes.fallback == "onl.friends.done" }
        withTransaction(\.disablesAnimations, true) { p2p.deviceSync = .waiting(messages: 0, chats: 0) }
        waitUntil { syncShown(scopes) }
        XCTAssertTrue(syncShown(scopes), "\(scopes.fallback ?? "no scope"): \(scopes.targets.map(\.id).sorted())")
        let goOn = try XCTUnwrap(scopes.targets.first { $0.id == "onl.sync.continue" })
        withTransaction(\.disablesAnimations, true) { goOn.activate() }
        waitUntil { scopes.fallback == "onl.friends.done" }
        XCTAssertEqual(scopes.fallback, "onl.friends.done")
        XCTAssertNil(p2p.deviceSync)
    }
}
#endif
