import XCTest
@testable import OnlineKit

@MainActor final class BurrowLogTests: XCTestCase {
    func testTheLogGoesToTheAppsLogFolder() {
        let folder = OnlineStores.logFolder(bundle: .main)
        #if os(macOS)
        XCTAssertEqual(folder.deletingLastPathComponent().lastPathComponent, "Logs")
        XCTAssertEqual(folder.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent, "Library")
        #else
        XCTAssertEqual(folder, OnlineStores.appFolder(bundle: .main))
        #endif
    }

    func testBurrowsLogStartsOnceInItsFolder() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        P2PFriends.startBurrowLog(folder: folder)
        P2PFriends.startBurrowLog(folder: folder)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path), "the folder is made for it")
    }
}
