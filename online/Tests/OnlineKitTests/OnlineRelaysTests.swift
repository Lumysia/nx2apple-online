import XCTest
@testable import OnlineKit

@MainActor final class OnlineRelaysTests: XCTestCase {
    private var folder: URL!
    private let defaults: [OnlineRelays.Kind: [String]] = [.relay: ["https://one.example/", "https://two.example/"], .board: ["wss://board.example"]]

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private var file: URL { folder.appendingPathComponent(OnlineRelays.fileName) }

    func testNoFileMeansBurrowsDefaults() {
        let relays = OnlineRelays(folder: folder, defaults: defaults)
        XCTAssertEqual(relays.list(.relay), defaults[.relay])
        XCTAssertTrue(relays.usesDefaults(.relay))
        XCTAssertNil(relays.network.relays)
        XCTAssertNil(relays.network.nostr)
    }

    func testAChangedListIsKeptAndBackToTheDefaultsRemovesTheFile() {
        let relays = OnlineRelays(folder: folder, defaults: defaults)
        relays.set(["https://one.example/", "https://mine.example"], .relay)
        XCTAssertEqual(OnlineRelays(folder: folder, defaults: defaults).list(.relay), ["https://one.example/", "https://mine.example"])
        XCTAssertTrue(relays.isDefault("https://one.example", .relay), "a trailing slash is the same address")
        XCTAssertFalse(relays.isDefault("https://mine.example", .relay))
        relays.set([], .board)
        XCTAssertEqual(relays.network.nostr, [], "no boards: the DHT only")
        relays.set(["https://ONE.example", "https://two.example"], .relay)
        relays.set(["wss://board.example/"], .board)
        XCTAssertTrue(relays.usesDefaults(.relay))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testTheLastRelayStaysButBoardsMayAllGo() {
        let relays = OnlineRelays(folder: folder, defaults: defaults)
        XCTAssertTrue(relays.canRemove(.relay))
        relays.set(["https://one.example/"], .relay)
        XCTAssertFalse(relays.canRemove(.relay))
        relays.set(["wss://board.example"], .board)
        XCTAssertTrue(relays.canRemove(.board))
    }

    func testOnlyHttpsRelaysAndWssBoards() {
        XCTAssertEqual(OnlineRelays.address("  https://relay.example ", .relay), "https://relay.example")
        XCTAssertNil(OnlineRelays.address("http://relay.example", .relay))
        XCTAssertNil(OnlineRelays.address("relay.example", .relay))
        XCTAssertNil(OnlineRelays.address("https://relay.example", .board))
        XCTAssertEqual(OnlineRelays.address("wss://nos.lol", .board), "wss://nos.lol")
    }

    func testAnUnreadableFileFallsBackToTheDefaults() throws {
        try Data(#"{"relays":["relay.example"],"boards":["wss://b.example"]}"#.utf8).write(to: file)
        let relays = OnlineRelays(folder: folder, defaults: defaults)
        XCTAssertTrue(relays.usesDefaults(.relay))
        XCTAssertEqual(relays.list(.board), ["wss://b.example"])
    }
}
