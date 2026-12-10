import XCTest
@testable import OnlineKit

@MainActor final class OnlineLogFileTests: XCTestCase {
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("online-log-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        OnlineLog.file = nil
        try? FileManager.default.removeItem(at: folder)
    }

    func testNotesGoToTheFileAndTheLastRunIsKeptBesideIt() throws {
        let file = folder.appendingPathComponent("online-log.txt")
        try Data("rooms: the last run\n".utf8).write(to: file)

        OnlineLog.file = file
        OnlineLog.note("rooms", "joined the room K7P4-QX2M-9TDA for 010047700D540000")
        OnlineLog.note("rooms", "start 010047700D540000: in the room")

        let previous = OnlineLog.previous(of: file)
        XCTAssertEqual(previous.lastPathComponent, "online-log.prev.txt")
        XCTAssertEqual(try String(contentsOf: previous, encoding: .utf8), "rooms: the last run\n")
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasSuffix(" rooms: joined the room K7P4-QX2M-9TDA for 010047700D540000"))
        XCTAssertTrue(lines[1].hasSuffix(" rooms: start 010047700D540000: in the room"))
    }

    func testWithoutAFileNotesStayInMemory() {
        OnlineLog.file = nil
        OnlineLog.clear()
        OnlineLog.note("rooms", "nothing written")
        XCTAssertEqual(OnlineLog.recent, ["rooms: nothing written"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
    }
}
