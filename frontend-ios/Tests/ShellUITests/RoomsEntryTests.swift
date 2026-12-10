import XCTest
@testable import ShellUI

@MainActor final class RoomsEntryTests: XCTestCase {
    func testFriendsRoomsSaysHowManyAreOpenOnlyWhenThereAreSome() {
        XCTAssertEqual(RoomsEntry.friendsTitle(count: 0), ShellStrings.text("Friends' rooms"))
        XCTAssertEqual(RoomsEntry.friendsTitle(count: 2), ShellStrings.text("Friends' rooms (\(String(2)))"))
        XCTAssertNotEqual(RoomsEntry.friendsTitle(count: 2), RoomsEntry.friendsTitle(count: 0))
    }
}
