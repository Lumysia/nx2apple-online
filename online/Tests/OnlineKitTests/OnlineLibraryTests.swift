import XCTest
@testable import OnlineKit

@MainActor final class OnlineLibraryTests: XCTestCase {
    override func tearDown() async throws {
        OnlineLibrary.lookup = { _ in nil }
        OnlineLibrary.all = { [] }
        OnlineTitles.learned = [:]
    }

    private func use(_ games: [OnlineGameInfo]) {
        OnlineLibrary.lookup = { id in games.first { $0.titleID == id } }
        OnlineLibrary.all = { games }
    }

    func testTheGameTravelsWithItsVersion() {
        XCTAssertEqual(PresenceGame.decode(PresenceGame.encode(name: "Pokémon Scarlet", version: "4.0.0")).name, "Pokémon Scarlet")
        XCTAssertEqual(PresenceGame.decode(PresenceGame.encode(name: "Pokémon Scarlet", version: "4.0.0")).version, "4.0.0")
        XCTAssertEqual(PresenceGame.encode(name: "Kart", version: ""), "Kart")
        XCTAssertEqual(PresenceGame.decode("Kart").version, "")
    }

    func testAFriendsGameIsNamedFromTheLibraryElseWhatTheySentNeverTheId() {
        OnlineLibrary.lookup = { $0 == "0100A3D008C5C000" ? OnlineGameInfo(titleID: $0, name: "宝可梦 朱", version: "3.0.1") : nil }
        XCTAssertEqual(OnlineLibrary.name(of: OnlinePresence(status: .active, titleID: "0100a3d008c5c000", game: "Pokémon Scarlet")), "宝可梦 朱")
        XCTAssertEqual(OnlineLibrary.name(of: OnlinePresence(status: .active, titleID: "0100000000010000", game: "Other")), "Other")
        XCTAssertEqual(OnlineLibrary.name(of: OnlinePresence(status: .active, titleID: "0100000000010000")), "")
        XCTAssertEqual(OnlinePresence.playing("0100a3d008c5c000").game, "宝可梦 朱")
        XCTAssertEqual(OnlinePresence.playing("0100a3d008c5c000").version, "3.0.1")
    }

    func testVersionsCompare() {
        OnlineLibrary.lookup = { OnlineGameInfo(titleID: $0, name: "x", version: "3.0.1") }
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: "0100A3D008C5C000", theirs: "3.0.1"), .same)
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: "0100A3D008C5C000", theirs: "4.0.0"), .different(theirs: "4.0.0", mine: "3.0.1"))
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: "0100A3D008C5C000", theirs: ""), .unknown)
    }

    func testTheIdsComeFromTheControlData() {
        var nacp = Data(count: 0x4000)
        let ids: [UInt64] = [0x0100A3D008C5C000, 0x01008F6008C5E000, 0x0100A3D008C5C000, 0, 0, 0, 0, 0]
        for (slot, id) in ids.enumerated() {
            for i in 0..<8 { nacp[0x30B0 + slot * 8 + i] = UInt8((id >> (i * 8)) & 0xFF) }
        }
        XCTAssertEqual(OnlineTitles.communicationIDs(nacp: nacp), ["0100A3D008C5C000", "01008F6008C5E000"])
        XCTAssertEqual(OnlineTitles.communicationIDs(nacp: Data(count: 0x100)), [])
    }

    func testScarletPlaysInAVioletRoomBecauseItsControlDataListsViolet() {
        use([OnlineGameInfo(titleID: "0100A3D008C5C000", name: "Scarlet", communicationIDs: ["0100A3D008C5C000", "01008F6008C5E000"])])
        let violet = OnlineRoom(titleID: "01008F6008C5E000", code: "K7P4-QX2M-9TDA", hosting: false, players: 2)
        XCTAssertTrue(violet.isFor("0100a3d008c5c000"))
        XCTAssertTrue(violet.isFor("01008F6008C5E000"))
        XCTAssertEqual(OnlineLibrary.owned(for: "01008F6008C5E000")?.titleID, "0100A3D008C5C000")
    }

    func testARegionalReleaseWithItsOwnTitleIdSharesTheCommunicationId() {
        use([OnlineGameInfo(titleID: "0100111100002000", name: "Asia", communicationIDs: ["0100111100001000"])])
        XCTAssertFalse(OnlineTitles.playTogether("0100111100003000", "0100111100002000"), "nothing known about the other release yet")
        OnlineTitles.learn("0100111100003000", ids: ["0100111100001000"])
        XCTAssertTrue(OnlineTitles.playTogether("0100111100003000", "0100111100002000"))
    }

    func testAnUnrelatedGameDoesNotMatch() {
        use([OnlineGameInfo(titleID: "0100A3D008C5C000", name: "Scarlet", communicationIDs: ["0100A3D008C5C000", "01008F6008C5E000"])])
        XCTAssertFalse(OnlineTitles.playTogether("0100A3D008C5C000", "0100000000010000"))
        XCTAssertNil(OnlineLibrary.owned(for: "0100000000010000"))
    }

    func testPresenceCarriesTheIdsAndTheReceiverLearnsThem() {
        let sent = PresenceGame.encode(name: "Asia", version: "1.0.0", ids: ["0100111100001000"])
        let read = PresenceGame.decode(sent)
        XCTAssertEqual(read.name, "Asia")
        XCTAssertEqual(read.version, "1.0.0")
        XCTAssertEqual(read.ids, ["0100111100001000"])
        XCTAssertEqual(PresenceGame.decode(PresenceGame.encode(name: "Kart", version: "")).ids, [])
    }

    func testAGameTravelsInPresenceAsTheAppsOwnBytes() throws {
        let game = OnlinePresence(status: .active, titleID: "0100A3D008C5C000", game: "Pokémon Scarlet", version: "3.0.1",
                                  communicationIDs: ["0100A3D008C5C000", "01008F6008C5E000"], room: "nx2a-online://room/0100A3D008C5C000/K7P4-QX2M-9TDA")
        XCTAssertEqual(OnlinePresence(game.burrow), game)
        guard case .active(let activity, _) = game.burrow else { return XCTFail("a game is an activity") }
        XCTAssertLessThan(activity.count, 1024 - 64, "fits Burrow's limit with the room")
        XCTAssertEqual(OnlinePresence(.active(activity: Data(), room: nil)).titleID, "", "an empty activity is no title")
    }
}
