import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
@testable import OnlineKit

@MainActor final class HeatWarningTests: XCTestCase {
    func testPlayWarnsOnlyWhileTheMacIsHotInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let hot = DeviceHeat(state: { .serious })
        let cool = DeviceHeat(state: { .fair })
        XCTAssertTrue(hot.hot)
        XCTAssertFalse(cool.hot)
        for lang in Lang.all {
            let loc = Localizer(lang)
            XCTAssertFalse(loc.t("online.heat.short").isEmpty)
            let warm = try XCTUnwrap(FriendsCaptureTests.png(HeatWarning(heat: hot), loc: loc, size: CGSize(width: 240, height: 40)), lang.code)
            let quiet = try XCTUnwrap(FriendsCaptureTests.png(HeatWarning(heat: cool), loc: loc, size: CGSize(width: 240, height: 40)), lang.code)
            XCTAssertGreaterThan(warm.count, quiet.count, "the warning draws only while hot (\(lang.code))")
        }
    }
}
