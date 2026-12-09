import XCTest
import BurrowKit
@testable import OnlineKit

@MainActor final class DeviceSyncTests: XCTestCase {
    private func until(_ done: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !done(), Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
    }

    func testALinkedDeviceShowsItsChatsArrivingWithARealBarAndClosesWhenTheyAreIn() {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.startDeviceSync()
        XCTAssertEqual(p2p.deviceSync, .waiting(messages: 0, chats: 0))
        p2p.handle(.history(person: "mio", added: 3))
        XCTAssertEqual(p2p.deviceSync, .waiting(messages: 3, chats: 1), "chats arriving before the count are counted")
        p2p.handle(.syncing(device: "mac", conversations: 2, messages: 10))
        XCTAssertEqual(p2p.deviceSync, .syncing(received: 0, expected: 10, fraction: 0), "the other device said how many come: a real bar")
        p2p.handle(.history(person: "kaito", added: 4))
        XCTAssertEqual(p2p.deviceSync, .syncing(received: 4, expected: 10, fraction: 0.4))
        p2p.handle(.history(person: "mio", added: 6))
        XCTAssertNil(p2p.deviceSync, "everything announced arrived: the screen closes")
    }

    func testNoOtherDeviceAnsweringSaysSoAndContinueCloses() async throws {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.syncPatience = .milliseconds(20)
        p2p.startDeviceSync()
        try await until { p2p.deviceSync == .unreachable }
        XCTAssertEqual(p2p.deviceSync, .unreachable)
        p2p.handle(.history(person: "mio", added: 2))
        XCTAssertEqual(p2p.deviceSync, .unreachable, "the answer stays until the player continues")
        p2p.continueWithoutWaiting()
        XCTAssertNil(p2p.deviceSync)
    }

    func testTheSyncEndsWhenTheOtherDevicesGoQuiet() async throws {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.syncQuiet = .milliseconds(20)
        p2p.startDeviceSync()
        p2p.handle(.history(person: "mio", added: 5))
        try await until { p2p.deviceSync == nil }
        XCTAssertNil(p2p.deviceSync, "the counts are a guide, the quiet ends it")
    }

    func testContinuingWithoutWaitingClosesAtOnce() {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.startDeviceSync()
        p2p.continueWithoutWaiting()
        XCTAssertNil(p2p.deviceSync)
        p2p.handle(.history(person: "mio", added: 1))
        XCTAssertNil(p2p.deviceSync, "chats keep arriving in the background without the screen")
    }
}
