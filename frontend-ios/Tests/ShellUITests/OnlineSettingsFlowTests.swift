#if os(iOS)
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class OnlineSettingsFlowTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.rootViewController?.dismiss(animated: false)
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    private func host<V: View>(_ view: V, scopes: OnlineFocusScopes) {
        let link = OnlineFocusLink(scopes: scopes, handle: { _ in })
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 3600))
        window.rootViewController = UIHostingController(rootView: view.environment(\.onlineFocus, link))
        window.makeKeyAndVisible()
        self.window = window
    }

    private func waitUntil(_ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(20)
        while !condition() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
    }

    private func ids(_ scopes: OnlineFocusScopes) -> Set<String> { Set(scopes.targets.map(\.id)) }

    private func open(_ id: String, in scopes: OnlineFocusScopes) throws {
        waitUntil { ids(scopes).contains(id) }
        let target = try XCTUnwrap(scopes.targets.first { $0.id == id }, "\(id) is not on screen: \(ids(scopes).sorted())")
        withTransaction(\.disablesAnimations, true) { target.activate() }
    }

    private func onlineSettingsAreShown(in scopes: OnlineFocusScopes) -> Bool {
        let shown = ids(scopes)
        return scopes.fallback == "onl.settings.done"
            && shown.isSuperset(of: ["onl.settings.readReceipts", "onl.settings.network"])
            && shown.contains(where: { $0.hasPrefix("onl.relays.") })
            && shown.contains(where: { $0.hasPrefix("onl.boards.") })
            && shown.contains(where: { $0.hasPrefix("onl.pkarr.") })
            && shown.contains("onl.mail.ownAccount")
    }

    func testMyProfileKeepsTheProfileThingsAndOpensOnlineSettingsFromItsLastRow() throws {
        let scopes = OnlineFocusScopes()
        let players = [ShellPlayerProfile(id: ShellPlayerProfile.defaultID, slot: 1, name: "")]
        host(OnlineMyProfileView(players: players, activeSlot: 1, onSelect: { _ in }, onEdit: { _ in }, onAdd: {}), scopes: scopes)

        let profileThings: Set<String> = ["onl.profile.done", "onl.profile.add", "onl.profile.ask", "onl.profile.onlineSettings"]
        waitUntil { ids(scopes).isSuperset(of: profileThings) }
        XCTAssertTrue(ids(scopes).isSuperset(of: profileThings), "\(ids(scopes).sorted())")
        let rows = scopes.targets.filter { $0.id.hasPrefix("onl.profile.") && $0.id != "onl.profile.done" }
        XCTAssertEqual(rows.max { $0.frame.minY < $1.frame.minY }?.id, "onl.profile.onlineSettings")

        try open("onl.profile.onlineSettings", in: scopes)
        waitUntil { onlineSettingsAreShown(in: scopes) }
        XCTAssertEqual(scopes.fallback, "onl.settings.done")
        XCTAssertTrue(ids(scopes).isSuperset(of: ["onl.settings.done", "onl.settings.readReceipts", "onl.settings.network"]),
                      "\(ids(scopes).sorted())")
        XCTAssertTrue(ids(scopes).contains { $0.hasPrefix("onl.relays.") }, "\(ids(scopes).sorted())")
        XCTAssertTrue(ids(scopes).contains { $0.hasPrefix("onl.boards.") }, "\(ids(scopes).sorted())")
        XCTAssertTrue(ids(scopes).contains { $0.hasPrefix("onl.pkarr.") }, "\(ids(scopes).sorted())")
        XCTAssertTrue(ids(scopes).contains("onl.mail.ownAccount"), "\(ids(scopes).sorted())")
    }

    func testTheGearInTheFriendsHeaderOpensOnlineSettings() throws {
        let scopes = OnlineFocusScopes()
        host(OnlineFriendsView(), scopes: scopes)

        waitUntil { ids(scopes).isSuperset(of: ["onl.friends.done", "onl.settings.open"]) }
        XCTAssertTrue(ids(scopes).isSuperset(of: ["onl.friends.done", "onl.settings.open"]), "\(ids(scopes).sorted())")

        try open("onl.settings.open", in: scopes)
        waitUntil { onlineSettingsAreShown(in: scopes) }
        XCTAssertEqual(scopes.fallback, "onl.settings.done")
        XCTAssertTrue(ids(scopes).contains("onl.settings.network"), "\(ids(scopes).sorted())")
    }

    func testOnlineSettingsDoneGoesBackToWhereItWasOpened() throws {
        let scopes = OnlineFocusScopes()
        host(OnlineFriendsView(), scopes: scopes)
        try open("onl.settings.open", in: scopes)
        waitUntil { onlineSettingsAreShown(in: scopes) }
        try open("onl.settings.done", in: scopes)
        waitUntil { scopes.fallback == "onl.friends.done" }
        XCTAssertEqual(scopes.fallback, "onl.friends.done")
    }
}
#endif
