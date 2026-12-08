import XCTest
@testable import OnlineKit

final class AvatarColorTests: XCTestCase {
    func testTheFieldTakesOnlyAColour() {
        XCTAssertEqual(AvatarAnimals.background("#a1b2c3"), "#A1B2C3")
        XCTAssertNil(AvatarAnimals.background("coral"))
        XCTAssertNil(AvatarAnimals.background("#12345"))
        XCTAssertNil(AvatarAnimals.background(nil))
    }

    func testThePaletteIsDistinctAndValid() {
        XCTAssertEqual(Set(AvatarAnimals.backgrounds).count, AvatarAnimals.backgrounds.count)
        XCTAssertTrue(AvatarAnimals.backgrounds.allSatisfy { AvatarAnimals.background($0) == $0 })
    }
}
