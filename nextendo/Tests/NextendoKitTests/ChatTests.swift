import XCTest
@testable import NextendoKit

final class ChatTests: XCTestCase {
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
}
