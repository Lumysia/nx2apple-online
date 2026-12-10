import XCTest
import BurrowModel
@testable import OnlineKit

@MainActor final class OfflineGameFriendsTests: XCTestCase {
    func testAnOfflineStartListsEveryFriendWithNobodyInARoom() throws {
        let friends = [Person(id: "mio", username: "Mio", color: Look.color(forKey: "mio"), presence: OnlinePresence(status: .online).burrow),
                       Person(id: "kaito", username: "Kaito", color: Look.color(forKey: "kaito"))]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = try XCTUnwrap(GameFriends.write(friends, inRoom: [], in: folder, named: GameFriends.offlineFileName))
        XCTAssertEqual(url.lastPathComponent, "game-friends-offline.tsv", "the room's own file is never rewritten by an offline start")
        let rows = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false) }
        XCTAssertEqual(rows.count, friends.count)
        XCTAssertEqual(rows.map { String($0[1]) }, ["1", "0"], "online or offline, never in this room")
    }

    func testALocalOnlyPlayerStartsWithNoAccountAndNoFriends() {
        let environment = OnlineLaunch.offline(p2p: P2PFriends.sampleSetup())
        XCTAssertNil(environment["DM_NSA_ID"], "only an online identity is a linked account")
        XCTAssertNil(environment["DM_ONLINE_FRIENDS"])
    }
}
