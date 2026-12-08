import XCTest
@testable import OnlineKit

@MainActor final class ProfileLookTests: XCTestCase {
    private func profiles() -> OnlineProfiles {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        let defaults = TestDefaults.make("look")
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

    func testAProfileThatChoseLynxKeepsTheCatFaceOnce() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        let defaults = TestDefaults.make("lynx")
        let saved = ["default": OnlineProfiles.Profile(mode: .online, animal: "Lynx"), "mia": OnlineProfiles.Profile(mode: .local, animal: "Fox")]
        defaults.set(try JSONEncoder().encode(saved), forKey: "profiles.online")
        let moved = OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
        XCTAssertEqual(moved.animal("default"), "Cat")
        XCTAssertEqual(moved.animal("mia"), "Fox")
        moved.setAnimal("default", "Lynx")
        XCTAssertEqual(OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup()).animal("default"), "Lynx", "a Lynx chosen since stays")
    }

    func testOpeningProfilesWritesNothingWhenThereIsNothingToMove() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        let defaults = TestDefaults.make("quiet")
        _ = OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
        XCTAssertNil(defaults.object(forKey: "profiles.online"))
        XCTAssertNil(defaults.object(forKey: "profiles.lynxIsCat"))
        let later = OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
        later.add("mia", mode: .local, animal: "Lynx")
        XCTAssertEqual(OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup()).animal("mia"), "Lynx", "a Lynx chosen now stays")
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
        XCTAssertEqual(AvatarAnimals.emoji("cat"), "🐱")
        XCTAssertEqual(AvatarAnimals.emoji("lynx"), "🐆")
        XCTAssertEqual(AvatarAnimals.emoji("otter"), "🦦")
        XCTAssertNil(AvatarAnimals.emoji("zebracorn"))
        let stranger = OnlinePlayer(key: .p2p("someone"), username: "Kai", avatar: .animal("zebracorn"))
        XCTAssertNil(stranger.avatarEmoji)
        XCTAssertEqual(OnlinePlayer(key: .p2p("someone"), username: "Kai", avatar: .animal("cat")).avatarEmoji, "🐱")
    }
}
