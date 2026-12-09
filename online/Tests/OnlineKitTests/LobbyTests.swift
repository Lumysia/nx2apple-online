import XCTest
@testable import OnlineKit

@MainActor
final class LobbyTests: XCTestCase {
    override func tearDown() async throws {
        OnlineLibrary.lookup = { _ in nil }
        OnlineTitles.learned = [:]
    }

    // Two editions that play together list each other's local communication ids, as Scarlet and Violet do.
    private func editions() {
        let both = ["0100A3D008C5C000", "01008F6008C5E000"]
        OnlineLibrary.lookup = { id in
            switch id {
            case "0100A3D008C5C000": return OnlineGameInfo(titleID: id, name: "Scarlet", version: "3.0.1", communicationIDs: both)
            case "01008F6008C5E000": return OnlineGameInfo(titleID: id, name: "Violet", version: "3.0.1", communicationIDs: both.reversed())
            default: return nil
            }
        }
    }

    func testAGameWatchesUnderItsTitleAndEveryIdItPlaysWith() {
        editions()
        XCTAssertEqual(P2PFriends.lobbyKeys(titleID: "01008f6008c5e000"), ["0100A3D008C5C000", "01008F6008C5E000"])
        XCTAssertEqual(P2PFriends.lobbyKeys(titleID: "0100AAAA00000000"), ["0100AAAA00000000"], "a game with no ids keeps its own")
    }

    func testEditionsThatPlayTogetherListAndWatchTheSameKey() {
        editions()
        let scarletHosts = P2PFriends.hostKey(titleID: "0100A3D008C5C000")
        XCTAssertEqual(scarletHosts, P2PFriends.hostKey(titleID: "01008F6008C5E000"))
        XCTAssertTrue(P2PFriends.lobbyKeys(titleID: "01008F6008C5E000").contains(scarletHosts), "a Violet player sees a Scarlet room")
        XCTAssertEqual(P2PFriends.lobbyTopics(titleID: "01008F6008C5E000", version: "3.0.1").count, 2)
    }

    func testAGameKnownOnlyFromAFriendsPresenceUsesWhatItLearned() {
        OnlineTitles.learn("0100BBBB00000000", ids: ["0100CCCC00000000"])
        XCTAssertEqual(P2PFriends.hostKey(titleID: "0100BBBB00000000"), "0100CCCC00000000")
        XCTAssertEqual(P2PFriends.hostKey(titleID: "0100DDDD00000000"), "0100DDDD00000000", "no ids: the title id")
    }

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
