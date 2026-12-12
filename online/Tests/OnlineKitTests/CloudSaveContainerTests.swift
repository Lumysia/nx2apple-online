import XCTest
@testable import OnlineKit

final class CloudSaveContainerTests: XCTestCase {
    func testTheMacFolderIsTheContainerInICloudDriveWhileICloudDriveIsOn() {
        let folder = CloudSaveContainer.macFolder(home: "/Users/a", exists: { $0 == "/Users/a/Library/Mobile Documents" })
        XCTAssertEqual(folder, "/Users/a/Library/Mobile Documents/iCloud~io~github~lumysia~nx2apple-online/Documents")
        XCTAssertNil(CloudSaveContainer.macFolder(home: "/Users/a", exists: { _ in false }), "iCloud Drive off: no default, nothing syncs")
    }

    @MainActor
    func testTheAppHearsOnlyWhenTheFolderChanges() {
        let folder = CloudSaveFolder(resolve: { nil })
        var heard = 0
        folder.start { heard += 1 }
        let documents = URL(fileURLWithPath: "/tmp/container/Documents")
        folder.settle(documents)
        folder.settle(documents)
        XCTAssertEqual(folder.documents, documents)
        XCTAssertEqual(heard, 1, "the same folder again changes nothing")
        folder.settle(nil)
        XCTAssertNil(folder.documents, "signing out of iCloud takes the default away")
        XCTAssertEqual(heard, 2)
    }
}
