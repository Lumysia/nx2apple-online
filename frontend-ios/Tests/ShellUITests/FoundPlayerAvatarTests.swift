import BurrowModel
import XCTest
@testable import ShellUI

final class FoundPlayerAvatarTests: XCTestCase {
    private func found(_ preset: String?) -> FoundPerson {
        FoundPerson(person: "k3x9person", name: "Kai", preset: preset, color: "#9AA3AD", invite: "")
    }

    func testAFoundPlayerShowsTheAnimalTheyChoseInAnyBurrowApp() {
        XCTAssertEqual(AddFriendView.animal(found("otter")), "Otter")
        XCTAssertEqual(AddFriendView.animal(found("Badger")), "Badger", "an animal only another app offers")
        XCTAssertNil(AddFriendView.animal(found("zebracorn")))
        XCTAssertNil(AddFriendView.animal(found(nil)))
    }
}
