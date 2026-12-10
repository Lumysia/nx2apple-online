import BurrowModel
@testable import OnlineKit
import XCTest
@testable import ShellUI

@MainActor final class RoomMemberDeviceTests: XCTestCase {
    func testAnOwnDeviceInTheRoomReadsByItsDeviceNameAndAFriendDoesNot() {
        let p2p = P2PFriends.sampleDevices()
        let phone = RoomMember(person: "sakura", name: "Sakura", host: false, connected: true, slot: 1, device: "phone")
        let mac = RoomMember(person: "sakura", name: "Sakura", host: true, connected: true, slot: 0, device: "mac")
        let friend = RoomMember(person: "mio", name: "Mio", host: false, connected: true, slot: 2, device: "mio-ipad")
        XCTAssertEqual(RoomControls.deviceLabel(of: phone, p2p: p2p), "iPhone")
        XCTAssertEqual(RoomControls.deviceLabel(of: mac, p2p: p2p), "MacBook Pro")
        XCTAssertNil(RoomControls.deviceLabel(of: friend, p2p: p2p))
        XCTAssertNotEqual(RoomControls.deviceLabel(of: phone, p2p: p2p), RoomControls.deviceLabel(of: mac, p2p: p2p),
                          "two of the player's devices in one room no longer read the same")
    }
}
