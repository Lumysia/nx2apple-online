import Darwin
import XCTest
import BurrowModel
@testable import OnlineKit

final class OnlineRoomTests: XCTestCase {
    func testALinkCarriesTheGameAndTheCode() {
        let code = OnlineRoom.makeCode()
        XCTAssertEqual(code.count, 14)
        XCTAssertEqual(code.split(separator: "-").count, 3)
        let room = OnlineRoom(titleID: "0100A3D008C5C000", code: code, hosting: true, players: 0)
        let read = OnlineRoom.read("  \(room.link)\n")
        XCTAssertEqual(read?.titleID, "0100A3D008C5C000")
        XCTAssertEqual(read?.code, code)
    }

    func testACodeReadsLooselyWhenTheGameIsKnown() {
        XCTAssertEqual(OnlineRoom.read("k7p4 qx2m 9tda", titleID: "0100a3d008c5c000")?.code, "K7P4-QX2M-9TDA")
        XCTAssertNil(OnlineRoom.read("k7p4 qx2m 9tda"), "a bare code needs the game")
        XCTAssertEqual(OnlineRoom.read("ｋ７ｐ４－ＱＸ２Ｍ　９ＴＤＡ", titleID: "0100a3d008c5c000")?.code, "K7P4-QX2M-9TDA", "a code typed with a full-width keyboard")
        XCTAssertNil(OnlineRoom.read("K7P4-QX2M-9TDÄ", titleID: "0100a3d008c5c000"), "codes are ASCII only")
        XCTAssertNil(OnlineRoom.read("nx2a-online://room/notatitle/K7P4-QX2M-9TDA"))
        XCTAssertNil(OnlineRoom.read("nx2a-online://friend/abc"))
    }

    @MainActor
    func testNoRoomGivesTheGameNothingExtra() {
        XCTAssertNil(P2PFriends(folder: FileManager.default.temporaryDirectory).roomEnvironment(titleID: "0100A3D008C5C000"))
    }

    func testSlotsGiveEveryMemberTheSameAddresses() {
        XCTAssertEqual(VlanAddress.text(VlanAddress.of(slot: 0)), "10.13.0.1")
        XCTAssertEqual(VlanAddress.text(VlanAddress.of(slot: 300)), "10.13.1.45")
        XCTAssertEqual(VlanAddress.slot(of: VlanAddress.of(slot: 7)), 7)
        XCTAssertNil(VlanAddress.slot(of: 0x0A0D_FFFF), "the broadcast address is no one")
        XCTAssertNil(VlanAddress.slot(of: 0x0A0E_0001), "outside the virtual LAN")
        XCTAssertTrue(VlanAddress.isBroadcast(0xFFFF_FFFF))
        for reserved in [VlanAddress.roomServer, VlanAddress.natCheck, VlanAddress.natCheckSecondary] {
            XCTAssertNil(VlanAddress.slot(of: reserved), "\(VlanAddress.text(reserved)) is no member")
        }
        XCTAssertFalse((0..<UInt16(32)).map(VlanAddress.of).contains(VlanAddress.roomServer))
    }

    func testTheRoomServerIsWhereverTheHostIs() {
        XCTAssertEqual(RoomServerRoute.of(serving: true, members: [(slot: 0, host: false), (slot: 1, host: true)]), .here)
        XCTAssertEqual(RoomServerRoute.of(serving: false, members: [(slot: 0, host: false), (slot: 3, host: true)]), .host(slot: 3))
        XCTAssertEqual(RoomServerRoute.of(serving: false, members: [(slot: 0, host: true), (slot: 1, host: false)]), .host(slot: 0))
        XCTAssertEqual(RoomServerRoute.of(serving: false, members: [(slot: 0, host: false), (slot: 1, host: false)]), .nobody)
    }

    func testABridgeProbeTellsALiveListenerFromAClosedOne() throws {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(fd, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, length) == 0 && Darwin.listen(fd, 4) == 0 && Darwin.getsockname(fd, $0, &length) == 0 }
        }
        XCTAssertTrue(bound)
        let port = UInt16(bigEndian: address.sin_port)
        var marked: UInt16 = 0
        XCTAssertTrue(VlanBridge.answers(on: port) { marked = $0 })
        XCTAssertNotEqual(marked, 0, "the probe names its own port first, so the bridge can drop it quietly")
        Darwin.close(fd)
        XCTAssertFalse(VlanBridge.answers(on: port) { _ in }, "a socket the system closed no longer answers")
    }

    func testTheEngineHeaderReadsBack() throws {
        let bytes = VlanHeader.make(VlanHeader.connect, address: VlanAddress.of(slot: 2), port: 11452, localPort: 50000)
        XCTAssertEqual(bytes.count, VlanHeader.size)
        let read = try XCTUnwrap(VlanHeader.read(bytes + [1, 2, 3]))
        XCTAssertEqual(read.kind, VlanHeader.connect)
        XCTAssertEqual(read.address, VlanAddress.of(slot: 2))
        XCTAssertEqual(read.port, 11452)
        XCTAssertEqual(read.localPort, 50000)
        XCTAssertNil(VlanHeader.read(Array(bytes.prefix(11))))
        XCTAssertNil(VlanHeader.read([0x4E, 0x58] + Array(bytes.dropFirst(2))))
    }

    func testAFrameNamesBothPorts() throws {
        let frame = try XCTUnwrap(VlanFrame.read(VlanFrame.make(toPort: 11452, fromPort: 61000) + [9]))
        XCTAssertEqual(frame.toPort, 11452)
        XCTAssertEqual(frame.fromPort, 61000)
    }

    func testAvatarsComeFromTheKey() {
        XCTAssertEqual(Look.color(forKey: "abc"), Look.color(forKey: "abc"))
        XCTAssertNotEqual(Look.color(forKey: "abc"), Look.color(forKey: "abd"))
        let madeUp = AvatarAnimals.madeUpName()
        XCTAssertTrue(AvatarAnimals.names.contains(madeUp.preset))
        XCTAssertTrue(madeUp.name.hasSuffix(madeUp.preset), "the made-up name and the avatar show the same animal")
        XCTAssertNotNil(AvatarAnimals.look.emoji(Look.animal(forKey: "anyone")))
    }

    @MainActor func testSavesSyncByWhoPlaysNotBySlot() {
        let defaults = TestDefaults.make("profiles")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("profiles-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("burrow/v1"), withIntermediateDirectories: true)
        let profiles = OnlineProfiles(defaults: defaults, root: root, p2p: P2PFriends(showing: nil))
        XCTAssertTrue(profiles.isOnline(OnlineProfiles.defaultID))
        XCTAssertEqual(profiles.folder(OnlineProfiles.defaultID), root)
        XCTAssertNil(profiles.service(OnlineProfiles.defaultID))
        profiles.add("kid", mode: .local)
        profiles.add("guest", mode: .online)
        profiles.noteCurrentPerson("person-a")
        let sync = profiles.saveSyncUsers(slots: [(OnlineProfiles.defaultID, 1), ("kid", 2), ("guest", 3)])
        let stem = "p_" + VlanBridge.networkAccountID(person: "person-a")
        XCTAssertEqual(sync, "\(stem):save,-")
        XCTAssertNotEqual(profiles.folder("guest"), root)
        XCTAssertNotNil(profiles.service("guest"))
    }

    func testTwoDevicesOfOnePlayerSayWhichIsWhich() {
        XCTAssertEqual(RoomProfile.nickname("Livia"), "Livia")
        XCTAssertEqual(RoomProfile.nickname("Livia", device: "iPhone"), "Livia (iPhone)")
        let long = RoomProfile.nickname(String(repeating: "名", count: 20), device: "iPhone 2")
        XCTAssertTrue(long.hasSuffix(" (iPhone 2)"))
        XCTAssertLessThanOrEqual(long.utf8.count, 32)
        let huge = RoomProfile.nickname("Livia", device: String(repeating: "x", count: 40))
        XCTAssertLessThanOrEqual(huge.utf8.count, 32)
    }

    func testThePersonOnlyAccountIsStableOutsideTheRoom() {
        let one = VlanBridge.networkAccountID(person: "person-a")
        XCTAssertEqual(one, VlanBridge.networkAccountID(person: "person-a"))
        XCTAssertNotEqual(one, VlanBridge.networkAccountID(person: "person-b"))
        XCTAssertEqual(one.count, 16)
        XCTAssertNotNil(UInt64(one, radix: 16))
    }

    func testEachDeviceOfOnePlayerHasItsOwnNetworkAccount() {
        let friend = Person(id: "person-a", username: "Ari", name: "Ari", favorite: true)
        let host = RoomMember(person: friend.id, name: "Ari", host: true, connected: true, device: "device-a")
        let guest = RoomMember(person: friend.id, name: "Ari", host: false, connected: true, slot: 1, device: "device-b")
        let outside = VlanBridge.networkAccountID(person: friend.id)
        XCTAssertNotEqual(host.networkAccountID, outside)
        XCTAssertNotEqual(guest.networkAccountID, outside)
        XCTAssertNotEqual(host.networkAccountID, guest.networkAccountID)
        XCTAssertEqual(host.networkAccountID, VlanBridge.networkAccountID(person: friend.id, device: "device-a"))
        XCTAssertNotEqual(host.networkAccountID, VlanBridge.networkAccountID(person: "person-b", device: "device-a"))
        let first = "\(host.networkAccountID)\t2\t1\tAri\n"
        let second = "\(guest.networkAccountID)\t2\t1\tAri\n"
        XCTAssertEqual(GameFriends.lines([friend], inRoom: [host, guest]), first + second)
        XCTAssertEqual(GameFriends.lines([friend], inRoom: [guest]), second)
        XCTAssertEqual(GameFriends.lines([friend], inRoom: []), "\(outside)\t0\t1\tAri\n")
    }

    func testTheLocalPlayTableIsValidAndWrittenOnce() throws {
        let table = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(LocalPlayTable.json.utf8)) as? [String: Any])
        XCTAssertFalse((table["version"] as? String ?? "").isEmpty)
        let entries = try XCTUnwrap(table["entries"] as? [[String: Any]])
        XCTAssertFalse(entries.isEmpty)
        for entry in entries {
            XCTAssertTrue((entry["symbol"] as? String ?? "").hasPrefix("_ZN"))
            XCTAssertFalse((entry["modes"] as? [String] ?? []).isEmpty)
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let files = LocalPlayTable.files(in: folder)
        XCTAssertEqual(try String(contentsOf: files.table, encoding: .utf8), LocalPlayTable.json)
        XCTAssertEqual(files.override.lastPathComponent, "localplay.json")
    }

    func testALinkReadsItsRegionAndQuality() {
        let relayed = RoomLink(rttMs: 74.4, direct: false, relay: "use1-1.relay.n0.iroh.link")
        XCTAssertEqual(relayed.region, "use1")
        XCTAssertEqual(relayed.regionLabel, "USE1", "the relay's own code, from its host name")
        XCTAssertEqual(relayed.milliseconds, 74)
        XCTAssertEqual(relayed.quality, .ok)
        XCTAssertEqual(RoomLink(rttMs: 12, direct: true, relay: "euc1-1.relay.n0.iroh.link").region, nil)
        XCTAssertEqual(RoomLink(rttMs: 200, direct: false, relay: "relay.example.org").regionLabel, "relay.example.org", "a relay without a region code shows its host")
        XCTAssertEqual(RoomLink(rttMs: 90, direct: false, relay: "sa1-2.relay.example").regionLabel, "SA1", "a region no table knows shows as given")
        XCTAssertEqual(RoomLink(rttMs: 200, direct: false, relay: nil).quality, .poor)
        XCTAssertEqual(RoomLink(rttMs: 59, direct: true, relay: nil).quality, .good)
    }

    func testEveryoneListsTheHostFirstAndIncludesThisDevice() {
        var room = OnlineRoom(titleID: "0100000000010000", code: "AAAA-BBBB-CCCC", hosting: false, players: 2,
                              members: [RoomMember(person: "p", name: "Mio", host: false, connected: true, slot: 1),
                                        RoomMember(person: "h", name: "Kai", host: true, connected: true, slot: 0)])
        room.me = RoomMember(person: "p", name: "Mio (iPhone)", host: false, connected: true, slot: 2)
        XCTAssertEqual(room.everyone.map(\.slot), [0, 1, 2])
        XCTAssertEqual(Set(room.everyone.map(\.id)).count, 3, "one person on two devices is two rows")
        XCTAssertTrue(room.isMe(room.everyone[2]))
        XCTAssertFalse(room.isMe(room.everyone[1]))
    }
}
