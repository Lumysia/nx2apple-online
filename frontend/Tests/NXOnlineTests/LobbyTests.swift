import XCTest
@testable import NXOnline

final class LobbyTests: XCTestCase {
    func testOnlyARealDisplayVersionOpensTheLobby() {
        XCTAssertEqual(LobbyVersion.usable("1.2.0"), "1.2.0")
        XCTAssertEqual(LobbyVersion.usable(" 3.0.1 "), "3.0.1")
        XCTAssertNil(LobbyVersion.usable(nil))
        XCTAssertNil(LobbyVersion.usable(""))
        XCTAssertNil(LobbyVersion.usable("v458752"), "a packed version is not what the game reports")
        XCTAssertNil(LobbyVersion.usable(String(repeating: "1", count: 17)))
    }
}
