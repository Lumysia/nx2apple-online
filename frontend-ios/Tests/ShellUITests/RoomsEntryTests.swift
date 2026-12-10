import XCTest
@testable import ShellUI

@MainActor final class RoomsEntryTests: XCTestCase {
    func testJoinWaitsForARoomLinkOrCode() {
        let titleID = "0100A3D008C5C000"
        XCTAssertFalse(RoomControls.canJoin("", titleID: titleID))
        XCTAssertFalse(RoomControls.canJoin("hello", titleID: titleID))
        XCTAssertFalse(RoomControls.canJoin("K7P4-QX2M", titleID: titleID))
        XCTAssertTrue(RoomControls.canJoin("k7p4 qx2m 9tda", titleID: titleID))
        XCTAssertTrue(RoomControls.canJoin(" nx2a-online://room/0400C3F00006E000/K7P4-QX2M-9TDA\n", titleID: titleID))
        XCTAssertFalse(RoomControls.canJoin("nx2a-online://room/0400C3F00006E000", titleID: titleID))
    }
}
