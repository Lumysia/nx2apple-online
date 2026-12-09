import XCTest
@testable import NXOnline

final class PanelSizeTests: XCTestCase {
    func testTheFirstHeightIsTakenAsIsAndLaterOnesAnimate() throws {
        let first = try XCTUnwrap(PanelSize.next(current: nil, measured: 312))
        XCTAssertEqual(first.height, 312)
        XCTAssertFalse(first.animated, "the popover opens at its final size")
        XCTAssertNil(PanelSize.next(current: 312, measured: 312.2))
        let later = try XCTUnwrap(PanelSize.next(current: 312, measured: 480))
        XCTAssertTrue(later.animated)
        XCTAssertNil(PanelSize.next(current: nil, measured: 0))
    }
}
