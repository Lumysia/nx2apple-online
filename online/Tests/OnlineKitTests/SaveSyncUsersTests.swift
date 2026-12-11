import XCTest
@testable import OnlineKit

final class SaveSyncUsersTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sync-users-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func put(_ name: String) throws { try Data("DMSYNC1\n".utf8).write(to: dir.appendingPathComponent(name)) }

    func testTheCheckFindsTheFileTheGameNamesByProfile() throws {
        let value = "p_fdc3e3681726f0b3:save"
        try put("p_fdc3e3681726f0b3.dmsync")
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 1, value: value, slotName: "save.dmsync", in: dir), "p_fdc3e3681726f0b3.dmsync",
                       "the game syncs with the profile's file, so the check before it looks there too")
    }

    func testAFileStillUnderItsOldNameIsTheOneUntilTheGameTakesItOver() throws {
        try put("save.dmsync")
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 1, value: "p_abc:save", slotName: "save.dmsync", in: dir), "save.dmsync")
        try put("p_abc.dmsync")
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 1, value: "p_abc:save", slotName: "save.dmsync", in: dir), "p_abc.dmsync")
    }

    func testEachSlotReadsItsOwnEntryLikeTheEngine() {
        let value = ",p_x:save_user2,-"
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 1, value: value, slotName: "save.dmsync", in: dir), "save.dmsync")
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 2, value: value, slotName: "save_user2.dmsync", in: dir), "p_x.dmsync")
        XCTAssertNil(SaveSyncUsers.fileName(slot: 3, value: value, slotName: "save_user3.dmsync", in: dir), "a profile that plays here only")
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 4, value: value, slotName: "save_user4.dmsync", in: dir), "save_user4.dmsync")
        XCTAssertEqual(SaveSyncUsers.entry(slot: 1, in: "../evil:save"), .slotName, "a name the engine refuses is the slot's own")
        XCTAssertEqual(SaveSyncUsers.fileName(slot: 1, value: nil, slotName: "save.dmsync", in: dir), "save.dmsync")
    }

    func testTheValueWrittenIsTheValueRead() {
        let entries: [SaveSyncUsers.Entry] = [.named("p_a", old: "save"), .slotName, .off, .slotName]
        let value = SaveSyncUsers.value(entries)
        XCTAssertEqual(value, "p_a:save,,-")
        XCTAssertEqual((1...4).map { SaveSyncUsers.entry(slot: $0, in: value) }, entries)
    }
}
