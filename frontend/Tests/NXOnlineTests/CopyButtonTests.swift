import XCTest
@testable import NXOnline

@MainActor final class CopyButtonTests: XCTestCase {
    func testCopiedShowsForAMomentThenGoesBack() async throws {
        let before = CopyFeedback.shownFor
        CopyFeedback.shownFor = 50_000_000
        defer { CopyFeedback.shownFor = before }
        CopyFeedback.shared.flash("rooms.copy")
        XCTAssertEqual(CopyFeedback.shared.shown, "rooms.copy")
        let deadline = Date().addingTimeInterval(15)
        while CopyFeedback.shared.shown != nil && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(CopyFeedback.shared.shown)
    }
}
