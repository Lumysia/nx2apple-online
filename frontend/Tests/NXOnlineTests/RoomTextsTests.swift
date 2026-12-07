import XCTest
@testable import NXOnline

@MainActor final class RoomTextsTests: XCTestCase {
    func testOnlyARoomGetsTheControllerNotice() {
        XCTAssertNil(OnlineGameStart.withRoomTexts(["DM_NETWORK": "online"])["DM_DISCONNECT_ROOM_TEXT"])
        let room = OnlineGameStart.withRoomTexts(["DM_NETWORK": "vlan", "DM_VLAN_IP": "10.13.0.2/16"])
        XCTAssertFalse((room["DM_DISCONNECT_ROOM_TEXT"] ?? "").isEmpty)
    }
}
