import XCTest
import BurrowModel
@testable import OnlineKit

final class AvatarColorTests: XCTestCase {
    func testThePaletteIsDistinctAndValid() {
        XCTAssertEqual(Set(AvatarAnimals.backgrounds).count, AvatarAnimals.backgrounds.count)
        XCTAssertTrue(AvatarAnimals.backgrounds.allSatisfy { Look.background($0) == $0 })
    }
}
