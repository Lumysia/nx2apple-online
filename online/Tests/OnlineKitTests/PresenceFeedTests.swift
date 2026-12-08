import Foundation
import XCTest
@testable import OnlineKit

@MainActor
final class PresenceFeedTests: XCTestCase {
    private func p2p() -> P2PFriends {
        P2PFriends(showing: OnlinePlayer(key: .p2p("lia"), username: "Lia"))
    }

    private func defaults() -> UserDefaults { TestDefaults.make("presence") }

    func testAPresenceWaitsForTheGameToRun() async throws {
        let friends = p2p()
        let feed = OnlinePresenceFeed(p2p: friends, defaults: defaults(), startWait: 0.5)
        feed.playing("0100000000010000") { false }
        try await Task.sleep(nanoseconds: 2_500_000_000)
        XCTAssertNil(friends.lastShared, "a game that never ran shows nothing")
        feed.playing("0100000000010000") { true }
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(friends.lastShared, OnlinePresence(status: .playing, titleID: "0100000000010000"))
    }

    func testAfterAGameThePlayerIsOnlineNotOffline() async throws {
        let friends = p2p()
        let feed = OnlinePresenceFeed(p2p: friends, defaults: defaults(), startWait: 0, interval: 0.2)
        var running = true
        feed.playing("0100000000010000") { running }
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(friends.lastShared?.status, .playing)
        running = false
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(friends.lastShared, OnlinePresence(status: .online), "quitting a game is not leaving")
    }

    func testTheChoiceSavedBeforeTheRenameIsKept() {
        let saved = defaults()
        saved.set("offline", forKey: "nextendo.presence")
        XCTAssertEqual(OnlinePresenceFeed(p2p: p2p(), defaults: saved).visibility, .offline)
        XCTAssertEqual(saved.string(forKey: "online.presence"), "offline")
        XCTAssertNil(saved.object(forKey: "nextendo.presence"))
        saved.set("online", forKey: "nextendo.presence")
        XCTAssertEqual(OnlinePresenceFeed(p2p: p2p(), defaults: saved).visibility, .offline, "a choice made since wins")
    }

    func testWhatFriendsSeeIsThePlayersChoice() async throws {
        let friends = p2p()
        let saved = defaults()
        let feed = OnlinePresenceFeed(p2p: friends, defaults: saved, startWait: 0)
        XCTAssertEqual(feed.visibility, .playing, "friends see the game by default")
        feed.playing("0100000000010000") { true }
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(friends.lastSharedWithFriends?.status, .playing)
        feed.visibility = .online
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(friends.lastSharedWithFriends, OnlinePresence(status: .online), "online hides the game")
        XCTAssertEqual(friends.lastShared?.status, .playing, "the player's own devices still see the game")
        feed.visibility = .offline
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(friends.lastSharedWithFriends, .offline)
        XCTAssertEqual(OnlinePresenceFeed(p2p: friends, defaults: saved).visibility, .offline, "the choice is kept")
    }

    func testRelaysAreAFileAway() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertNil(P2PRelays.load(in: folder), "no file: n0's public relays")
        let file = folder.appendingPathComponent(P2PRelays.fileName)
        try Data(#"{"relays":["https://relay.example"]}"#.utf8).write(to: file)
        XCTAssertEqual(P2PRelays.load(in: folder), ["https://relay.example"])
        try Data(#"{"relays":[]}"#.utf8).write(to: file)
        XCTAssertEqual(P2PRelays.load(in: folder), [], "direct connections only")
        try Data(#"{"relays":["relay.example"]}"#.utf8).write(to: file)
        XCTAssertNil(P2PRelays.load(in: folder), "not an address: the public relays")
    }
}
