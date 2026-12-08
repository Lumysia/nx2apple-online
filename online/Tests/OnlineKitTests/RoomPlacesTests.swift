import XCTest
@testable import OnlineKit

final class RoomPlacesTests: XCTestCase {
    func testPlacesGoFromTwoToThirtyTwoAndStartAtFour() {
        XCTAssertEqual(RoomPlaces.range, 2...32)
        XCTAssertEqual(RoomPlaces.usual, 4)
        XCTAssertEqual(RoomPlaces.clamped(64), 32)
        XCTAssertEqual(RoomPlaces.clamped(1), 2)
        XCTAssertEqual(RoomPlaces.clamped(8), 8)
    }

    func testATypedNumberIsClampedAndNeverEmpty() {
        XCTAssertEqual(RoomPlaces.typed("6", current: 4), 6)
        XCTAssertEqual(RoomPlaces.typed(" 12 ", current: 4), 12)
        XCTAssertEqual(RoomPlaces.typed("40", current: 4), 32)
        XCTAssertEqual(RoomPlaces.typed("1", current: 4), 2)
        XCTAssertEqual(RoomPlaces.typed("-3", current: 4), 2)
        XCTAssertEqual(RoomPlaces.typed("99999999999999999999999", current: 4), 32)
        XCTAssertEqual(RoomPlaces.typed("", current: 5), 5)
        XCTAssertEqual(RoomPlaces.typed("four", current: 5), 5)
        XCTAssertEqual(RoomPlaces.typed("", current: 40), 32)
    }
}
