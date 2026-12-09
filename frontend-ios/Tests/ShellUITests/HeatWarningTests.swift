#if os(iOS)
@testable import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class HeatWarningTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    private func height(_ state: GameState, _ thermal: ProcessInfo.ThermalState) -> CGFloat {
        let tile = GameTile(id: "0100A3D008C5C000", title: "Animal Crossing", state: state)
        let actions = UIHostingController(rootView: GameLaunchActions(game: tile, primary: {}, heat: DeviceHeat(state: { thermal })))
        return actions.sizeThatFits(in: CGSize(width: 600, height: 1000)).height
    }

    func testAHotDeviceWarnsUnderPlayOnly() {
        XCTAssertGreaterThan(height(.playable, .serious), height(.playable, .nominal))
        XCTAssertGreaterThan(height(.playable, .critical), height(.playable, .fair))
        XCTAssertEqual(height(.needsGameData, .serious), height(.needsGameData, .nominal), "nothing to play, nothing to warn about")
    }

    func testPlayStillWorksWhileHot() throws {
        let scopes = OnlineFocusScopes()
        let tile = GameTile(id: "0100A3D008C5C000", title: "Animal Crossing")
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 400))
        window.rootViewController = UIHostingController(rootView: GameLaunchActions(game: tile, primary: {}, heat: DeviceHeat(state: { .serious }))
            .onlineFocus("lib.play")
            .environment(\.onlineFocus, OnlineFocusLink(scopes: scopes, handle: { _ in })))
        window.makeKeyAndVisible()
        self.window = window
        let deadline = Date().addingTimeInterval(20)
        while !scopes.targets.contains(where: { $0.id == "lib.play" }) && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        XCTAssertTrue(scopes.targets.contains { $0.id == "lib.play" }, "\(scopes.targets.map(\.id))")
    }
}
#endif
