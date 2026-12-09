import XCTest
@testable import OnlineKit

final class GameScreenshotsTests: XCTestCase {
    func testScreenshotsAreFoundInGameFoldersAndAtTheTop() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let game = root.appendingPathComponent("0100A3D008C5C000", isDirectory: true)
        try fm.createDirectory(at: game, withIntermediateDirectories: true)
        let old = game.appendingPathComponent("old.png"), flat = root.appendingPathComponent("flat.jpg")
        try Data([1]).write(to: old)
        try Data([2]).write(to: flat)
        try Data([3]).write(to: root.appendingPathComponent("notes.txt"))
        try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -60)], ofItemAtPath: old.path)
        XCTAssertEqual(GameScreenshots.recent(in: root).map(\.lastPathComponent), ["flat.jpg", "old.png"], "newest first, iOS's flat album too")
        XCTAssertEqual(GameScreenshots.recent(limit: 1, in: root).map(\.lastPathComponent), ["flat.jpg"])
        XCTAssertTrue(GameScreenshots.recent(in: root.appendingPathComponent("missing")).isEmpty)
    }
}
