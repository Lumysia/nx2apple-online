#if os(iOS)
import XCTest
@testable import ShellUI

@MainActor final class InGameOnlineTests: XCTestCase {
    func testTheFriendsPanelOverAGameTakesOnlyTheInput() {
        let model = InGameOnline()
        var input: [Bool] = []
        model.setGameInput = { input.append($0) }

        model.setPanel(open: true)
        XCTAssertTrue(input.isEmpty, "with no game running nothing is sent to it")
        model.setPanel(open: false)

        model.gameDidStart()
        model.setPanel(open: true)
        XCTAssertEqual(input, [false], "the panel takes the controller; the game keeps its focus and keeps running")
        model.setPanel(open: false)
        XCTAssertEqual(input, [false, true], "closing hands the input back")

        model.setPanel(open: true)
        model.gameDidEnd()
        XCTAssertEqual(input, [false, true, false, true], "a game that ends with the panel open gets its input back first")
        XCTAssertFalse(model.gameRunning)
    }
}
#endif
