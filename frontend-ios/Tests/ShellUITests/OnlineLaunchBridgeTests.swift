import XCTest
import OnlineKit

@MainActor final class OnlineLaunchBridgeTests: XCTestCase {
    func testARoomWhoseBridgeIsGoneDoesNotStartTheGameAgainstIt() async {
        OnlineLog.clear()
        let p2p = P2PFriends.sample(hosting: true)
        let start = await OnlineLaunch.environment(titleID: "0400C3F00006E000", p2p: p2p)
        XCTAssertEqual(start, .roomLost)
        XCTAssertTrue(OnlineLog.recent.contains { $0.contains("network bridge is gone") })
    }
}
