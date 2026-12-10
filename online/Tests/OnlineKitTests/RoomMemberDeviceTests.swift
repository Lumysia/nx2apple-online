import BurrowModel
import XCTest
@testable import OnlineKit

@MainActor final class RoomMemberDeviceTests: XCTestCase {
    func testAMemberOnAnotherOfMyDevicesReadsThatDevicesNameAndRing() throws {
        let me = Person(id: "sakura", username: "Sakura", name: "Sunny Otter", color: Look.color(forKey: "sakura"), avatar: .preset("Otter"))
        let phone = OwnDevice(device: "endpoint-phone", label: "iPhone", added: 1, this: true, keeper: true, color: "#E8618C")
        let tablet = OwnDevice(device: "endpoint-tablet", label: "iPad", added: 2, this: false, keeper: false, color: "#4C8DF6")
        let p2p = P2PFriends(showing: me, devices: [phone, tablet])
        var room = OnlineRoom(titleID: "0400C3F00006E000", code: "K7P4-QX2M-9TDA", hosting: true, players: 2, members: [
            RoomMember(person: "sakura", name: "Sakura", host: false, connected: true, slot: 1, device: "endpoint-tablet"),
            RoomMember(person: "kaito", name: "Kaito", host: false, connected: true, slot: 2, device: "endpoint-kaito")
        ])
        room.me = RoomMember(person: "sakura", name: "Sakura", host: true, connected: true, slot: 0, device: "endpoint-phone")
        p2p.room = room

        let rows = try XCTUnwrap(p2p.room).everyone
        let devices = rows.map { p2p.ownDevice(of: $0) }
        XCTAssertEqual(devices.map { $0?.label }, ["iPhone", "iPad", nil] as [String?])
        XCTAssertEqual(devices.map { $0?.color }, ["#E8618C", "#4C8DF6", nil] as [String?])
        XCTAssertEqual(devices.map { $0?.this }, [true, false, nil] as [Bool?])
    }
}
