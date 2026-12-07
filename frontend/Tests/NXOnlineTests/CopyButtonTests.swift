import XCTest
@testable import NXOnline

@MainActor final class CopyButtonTests: XCTestCase {
    func testCopiedShowsForAMomentThenGoesBack() async throws {
        let before = CopyFeedback.shownFor
        CopyFeedback.shownFor = 50_000_000
        defer { CopyFeedback.shownFor = before }
        CopyFeedback.shared.flash("rooms.copy")
        XCTAssertEqual(CopyFeedback.shared.shown, "rooms.copy")
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(CopyFeedback.shared.shown)
    }
}
