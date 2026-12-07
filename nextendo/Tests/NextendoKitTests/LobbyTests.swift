import XCTest
@testable import NextendoKit

final class LobbyTests: XCTestCase {
    func testTheTopicHoldsTheGameItsVersionAndTheBridge() {
        XCTAssertEqual(String(decoding: P2PFriends.lobbyTopic(titleID: "0100abc000010000", version: "1.2.0"), as: UTF8.self),
                       "nx2a-online:0100ABC000010000:1.2.0:vlan\(VlanBridge.protocolVersion)")
    }

    func testAPayloadFitsAKibibyteByShorteningTheNote() {
        let long = LobbyPayload(host: "Mio", game: "Clubhouse Games", note: String(repeating: "é", count: 2000)).encoded()
        XCTAssertLessThanOrEqual(long.count, LobbyPayload.limit)
        let read = LobbyPayload.read(long)
        XCTAssertEqual(read?.host, "Mio")
        XCTAssertEqual(read?.note.count, LobbyPayload.noteLimit)
        let huge = LobbyPayload(host: "Mio", game: String(repeating: "g", count: 3000), note: "hi").encoded()
        XCTAssertLessThanOrEqual(huge.count, LobbyPayload.limit)
        XCTAssertEqual(LobbyPayload.read(huge)?.host, "Mio")
    }

    func testOpenRoomsComeFirstThenTheFullest() {
        let now = Date()
        let list = [LobbyListing(id: "full", places: 4, free: 0, host: "A", updated: now),
                    LobbyListing(id: "one", places: 4, free: 3, host: "B", updated: now),
                    LobbyListing(id: "three", places: 4, free: 1, host: "C", updated: now.addingTimeInterval(-60)),
                    LobbyListing(id: "oneNewer", places: 8, free: 7, host: "D", updated: now.addingTimeInterval(10))]
        XCTAssertEqual(P2PFriends.sortedLobby(list).map(\.id), ["three", "oneNewer", "one", "full"])
    }
}
