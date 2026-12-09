#if os(iOS)
import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class SavedMessagesFlowTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    func testSavedMessagesIsPinnedInFriendsEvenEmptyAndOpensYourOwnChat() throws {
        let friends = OnlineFriends.sample()
        let saved = try XCTUnwrap(friends.p2p.savedMessages)
        XCTAssertTrue(friends.p2p.isSavedMessages(saved))
        XCTAssertFalse(friends.strangers().contains { $0.person == saved }, "it is not listed again among other chats")
        let scopes = OnlineFocusScopes()
        var route: FriendsRoute?
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 700, height: 1600))
        window.rootViewController = UIHostingController(rootView: NavigationStack {
            FriendsListView(friends: friends, selection: Binding(get: { route }, set: { route = $0 }), close: {})
        }
        .onlineSheet("onl.friends.done")
        .environment(\.onlineFocus, OnlineFocusLink(scopes: scopes, handle: { _ in })))
        window.makeKeyAndVisible()
        self.window = window
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))

        let target = try XCTUnwrap(scopes.targets.first { $0.id == "onl.friends.saved" }, "\(scopes.targets.map(\.id))")
        let first = scopes.targets.filter { $0.id.hasPrefix("onl.friends.") && $0.id != "onl.friends.done" && $0.id != "onl.settings.open" }
            .min { $0.frame.minY < $1.frame.minY }
        XCTAssertEqual(first?.id, "onl.friends.saved", "pinned at the top while no room is open")
        target.activate()
        XCTAssertEqual(route, .conversation(saved))
    }
}
#endif
