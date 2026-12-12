import XCTest
@testable import OnlineKit

final class SharedUserIDTests: XCTestCase {
    func testEnableOnOneDeviceAndDisableOnAnother() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = SharedUserID(folder: root, titleID: "010047700d540000", stem: "p_0123456789abcdef", slot: 3)
        let second = SharedUserID(folder: root.appendingPathComponent("010047700D540000"), titleID: first.titleID, stem: first.stem, slot: 1)
        XCTAssertFalse(first.enabled())
        try first.setEnabled(true, home: root, override: "1234")
        XCTAssertTrue(second.enabled())
        XCTAssertEqual(try String(contentsOf: second.file), "000000000000123478626c0000000003\n")
        XCTAssertThrowsError(try second.setEnabled(true, home: root, override: "abcd"))
        XCTAssertFalse(SharedUserID(folder: root, titleID: "010047700D541000", stem: first.stem, slot: 3).enabled())
        try second.setEnabled(false)
        XCTAssertFalse(first.enabled())
        try first.setEnabled(true, home: root, override: nil)
        let device = try String(contentsOf: root.appendingPathComponent("Library/Application Support/NX2Apple/device-uid"))
        XCTAssertTrue(try String(contentsOf: first.file).hasPrefix(device.dropLast()))
    }
}
