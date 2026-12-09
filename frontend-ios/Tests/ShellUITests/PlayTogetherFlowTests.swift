#if os(iOS)
import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class PlayTogetherFlowTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    func testAChatOffersARoomForEachGameOfTheLibrary() {
        let library = OnlineLibrary.all
        defer { OnlineLibrary.all = library }
        OnlineLibrary.all = { [OnlineGameInfo(titleID: "0400C3F00006E000", name: "Mario Kart World"),
                               OnlineGameInfo(titleID: "01006A800016E000", name: "Super Smash Bros. Ultimate")] }
        let friends = OnlineFriends.sample()
        let scopes = OnlineFocusScopes()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1400))
        window.rootViewController = UIHostingController(rootView: PlayTogetherInviteSheet(conversation: "mio", friends: friends)
            .environment(\.onlineFocus, OnlineFocusLink(scopes: scopes, handle: { _ in })))
        window.makeKeyAndVisible()
        self.window = window
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))

        let ids = Set(scopes.targets.map(\.id))
        XCTAssertTrue(ids.isSuperset(of: ["onl.together.cancel", "onl.together.game.0400C3F00006E000", "onl.together.game.01006A800016E000"]),
                      "\(ids.sorted())")
        XCTAssertFalse(ids.contains("onl.together.invite"), "out of a room there is no room to invite to")
    }

    func testPublicRoomsOpenFromTheirOwnButtonOnlyForAKnownVersion() {
        for (version, browses) in [("3.0.1", true), (nil, false)] as [(String?, Bool)] {
            let scopes = OnlineFocusScopes()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1400))
            window.rootViewController = UIHostingController(rootView: NavigationStack {
                Form { PublicRoomsSection(titleID: "0100A3D008C5C000", version: version, play: {}) }
            }
            .onlineSheet("onl.play.done")
            .environment(\.onlineFocus, OnlineFocusLink(scopes: scopes, handle: { _ in })))
            window.makeKeyAndVisible()
            self.window = window
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
            let ids = Set(scopes.targets.map(\.id))
            XCTAssertEqual(ids.contains("onl.lobby.browse"), browses, "\(version ?? "no version"): \(ids.sorted())")
            XCTAssertFalse(ids.contains { $0.hasPrefix("onl.lobby.join.") }, "public rooms are no longer listed in the Play sheet")
            window.isHidden = true
        }
    }
}
#endif
