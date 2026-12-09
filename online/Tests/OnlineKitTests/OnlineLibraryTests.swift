import XCTest
@testable import OnlineKit

@MainActor final class OnlineLibraryTests: XCTestCase {
    override func tearDown() async throws { OnlineLibrary.lookup = { _ in nil } }

    func testTheGameTravelsWithItsVersion() {
        XCTAssertEqual(PresenceGame.decode(PresenceGame.encode(name: "Pokémon Scarlet", version: "4.0.0")).name, "Pokémon Scarlet")
        XCTAssertEqual(PresenceGame.decode(PresenceGame.encode(name: "Pokémon Scarlet", version: "4.0.0")).version, "4.0.0")
        XCTAssertEqual(PresenceGame.encode(name: "Kart", version: ""), "Kart")
        XCTAssertEqual(PresenceGame.decode("Kart").version, "")
    }

    func testAFriendsGameIsNamedFromTheLibraryElseWhatTheySentNeverTheId() {
        OnlineLibrary.lookup = { $0 == "0100A3D008C5C000" ? OnlineGameInfo(titleID: $0, name: "宝可梦 朱", version: "3.0.1") : nil }
        XCTAssertEqual(OnlineLibrary.name(of: OnlinePresence(status: .playing, titleID: "0100a3d008c5c000", game: "Pokémon Scarlet")), "宝可梦 朱")
        XCTAssertEqual(OnlineLibrary.name(of: OnlinePresence(status: .playing, titleID: "0100000000010000", game: "Other")), "Other")
        XCTAssertEqual(OnlineLibrary.name(of: OnlinePresence(status: .playing, titleID: "0100000000010000")), "")
        XCTAssertEqual(OnlinePresence.playing("0100a3d008c5c000").game, "宝可梦 朱")
        XCTAssertEqual(OnlinePresence.playing("0100a3d008c5c000").version, "3.0.1")
    }

    func testVersionsCompare() {
        OnlineLibrary.lookup = { OnlineGameInfo(titleID: $0, name: "x", version: "3.0.1") }
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: "0100A3D008C5C000", theirs: "3.0.1"), .same)
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: "0100A3D008C5C000", theirs: "4.0.0"), .different(theirs: "4.0.0", mine: "3.0.1"))
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: "0100A3D008C5C000", theirs: ""), .unknown)
    }
}
