import XCTest
import BurrowKit
@testable import OnlineKit

final class ChatTests: XCTestCase {
    func testADeletedMessageShowsNothingAndAnEditedOneSaysSo() {
        func entry(mine: Bool, edited: UInt64?, retracted: Bool) -> InboxEntry {
            InboxEntry(seq: 1, id: Data([1, 2]), kind: .direct, author: "a", mine: mine, sent: 1_700_000_000_000, received: 1_700_000_000_000,
                       text: "hi", replyTo: nil, attachments: [Attachment(hash: Data([9]), key: Data([8]), size: 3, name: "a.png", mime: "image/png")],
                       delivered: true, edited: edited, retracted: retracted, held: false)
        }
        let gone = ChatMessage(entry(mine: true, edited: nil, retracted: true))
        XCTAssertTrue(gone.retracted)
        XCTAssertEqual(gone.text, "")
        XCTAssertTrue(gone.attachments.isEmpty)
        XCTAssertFalse(gone.canChange)
        let changed = ChatMessage(entry(mine: true, edited: 1_700_000_060_000, retracted: false))
        XCTAssertEqual(changed.edited, Date(timeIntervalSince1970: 1_700_000_060))
        XCTAssertTrue(changed.canChange)
        XCTAssertFalse(ChatMessage(entry(mine: false, edited: nil, retracted: false)).canChange, "only the author changes a message")
    }

    func testReadByCountsWhoReadAMessage() {
        let message = ChatMessage(id: "m", seq: 5, author: "me", mine: true, sent: Date(), text: "hi")
        let chat = ChatConversation(person: "group-1", unread: 0, last: nil, muted: false, readBy: ["ana": 7, "bo": 4, "cy": 5])
        XCTAssertEqual(chat.readers(of: message), ["ana", "cy"])
        XCTAssertEqual(ChatConversation(person: "ana", unread: 0, last: nil, muted: false).readers(of: message), [])
    }

    func testAMessageFilledInLaterSitsWhereItWasSent() {
        let new = ChatMessage(id: "new", seq: 1, author: "a", mine: false, sent: Date(timeIntervalSince1970: 200), text: "new")
        let old = ChatMessage(id: "old", seq: 2, author: "a", mine: true, sent: Date(timeIntervalSince1970: 100), text: "old")
        let same = ChatMessage(id: "same", seq: 3, author: "a", mine: true, sent: Date(timeIntervalSince1970: 200), text: "same")
        XCTAssertEqual([new, same, old].sorted(by: ChatMessage.inOrder).map(\.id), ["old", "new", "same"])
    }

    func testStampsReadInMillisecondsOrSeconds() {
        XCTAssertEqual(ChatMessage.timeScale(1_765_000_000_000), 1000)
        XCTAssertEqual(ChatMessage.timeScale(1_765_000_000), 1)
    }

    func testAPictureKeepsItsKindAndExtension() {
        let shot = ChatAttachment(hash: [0xab, 0x01], size: 10, name: "2026-12-07 shot.PNG", mime: "image/png")
        XCTAssertTrue(shot.isImage)
        XCTAssertEqual(shot.id, "ab01")
        XCTAssertEqual(P2PFriends.fileExtension(shot), "png")
        XCTAssertEqual(P2PFriends.fileExtension(ChatAttachment(hash: [1], size: 1, name: "noext", mime: "image/jpeg")), "jpg")
        XCTAssertEqual(P2PFriends.mime(of: URL(fileURLWithPath: "/a/b.JPG")), "image/jpeg")
    }

    #if os(macOS)
    func testScreenshotsComeNewestFirstOverAllGames() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        for (game, name, age) in [("0100000000010000", "old.png", 300.0), ("0100000000020000", "new.jpg", 10.0), ("0100000000020000", "notes.txt", 0.0)] {
            let dir = root.appendingPathComponent(game)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let file = dir.appendingPathComponent(name)
            try Data([1]).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: file.path)
        }
        XCTAssertEqual(GameScreenshots.recent(in: root).map(\.lastPathComponent), ["new.jpg", "old.png"])
        XCTAssertEqual(GameScreenshots.recent(limit: 1, in: root).count, 1)
    }
    #endif

    func testANetworkFailureIsKnownByItsKindNotItsWords() {
        XCTAssertTrue(P2PFriends.isNetwork(BurrowError.Network(message: "anything at all")))
        XCTAssertTrue(P2PFriends.isNetwork(URLError(.timedOut)))
        XCTAssertFalse(P2PFriends.isNetwork(BurrowError.Inner(message: "connection timed out, unreachable")), "words alone say nothing")
        XCTAssertFalse(P2PFriends.isNetwork(BurrowError.Key(message: "bad key")))
    }
}
