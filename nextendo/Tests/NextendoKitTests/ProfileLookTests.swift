import XCTest
@testable import NextendoKit

@MainActor final class ProfileLookTests: XCTestCase {
    private func profiles() -> OnlineProfiles {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        let defaults = UserDefaults(suiteName: root.path)!
        return OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
    }

    // The top bar, the switcher and the editors draw a profile from OnlineProfiles; Friends, rooms and the game's picture
    // draw the player from its person. One online profile is one colour and one animal in all of them.
    func testAnOnlineProfileLooksLikeItsPlayerEverywhere() {
        let profiles = profiles()
        let person = "k3x9person"
        profiles.noteCurrentPerson(person)
        let id = OnlineProfiles.defaultID
        XCTAssertEqual(profiles.lookKey(id), person)
        XCTAssertEqual(profiles.color(id), AvatarAnimals.color(forKey: person))                        // Friends, rooms, chat
        XCTAssertEqual(profiles.animal(id), AvatarAnimals.animal(forKey: person))
        let friend = OnlinePlayer(key: .p2p(person), username: "Livia", color: AvatarAnimals.color(forKey: person))
        XCTAssertEqual(profiles.color(id), friend.color)
    }

    func testALocalProfileKeepsItsOwnLook() {
        let profiles = profiles()
        profiles.add("mia", mode: .local, animal: "Fox")
        XCTAssertEqual(profiles.lookKey("mia"), "mia")
        XCTAssertEqual(profiles.color("mia"), AvatarAnimals.color(forKey: "mia"))
        XCTAssertEqual(profiles.animal("mia"), "Fox")
    }
}

final class AnimalNameTests: XCTestCase {
    func testAnAnimalIsItselfOrAnInitialNeverAnotherAnimal() {
        XCTAssertEqual(AvatarAnimals.emoji("cat"), "🐈")
        XCTAssertEqual(AvatarAnimals.emoji("otter"), "🦦")
        XCTAssertNil(AvatarAnimals.emoji("zebracorn"))
        let stranger = OnlinePlayer(key: .p2p("someone"), username: "Kai", avatar: .animal("zebracorn"))
        XCTAssertNil(stranger.avatarEmoji)
        XCTAssertEqual(OnlinePlayer(key: .p2p("someone"), username: "Kai", avatar: .animal("cat")).avatarEmoji, "🐈")
    }
}
