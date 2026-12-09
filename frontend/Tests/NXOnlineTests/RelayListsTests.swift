import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
import BurrowModel
@testable import OnlineKit

@MainActor final class RelayListsTests: XCTestCase {
    func testEveryRelayListIncludingPkarrDrawsInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        for lang in Lang.all {
            let loc = Localizer(lang)
            for kind in Relays.Kind.allCases {
                let png = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage { RelayListCard(kind: kind) }, loc: loc,
                                                                size: CGSize(width: 900, height: 600)), lang.code)
                XCTAssertGreaterThan(png.count, 5_000, "the \(kind) list draws in \(lang.code)")
            }
        }
    }
}
