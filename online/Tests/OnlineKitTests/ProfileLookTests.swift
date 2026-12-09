import XCTest
import BurrowModel
@testable import OnlineKit

@MainActor final class ProfileLookTests: XCTestCase {
    private func profiles() -> OnlineProfiles {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("burrow/v1"), withIntermediateDirectories: true)
        let defaults = TestDefaults.make("look")
        return OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
    }

    func testAnOnlineProfileLooksLikeItsPlayerEverywhere() {
        let profiles = profiles()
        let person = "k3x9person"
        profiles.noteCurrentPerson(person)
        let id = OnlineProfiles.defaultID
        XCTAssertEqual(profiles.lookKey(id), person)
        XCTAssertEqual(profiles.color(id), Look.color(forKey: person), "Friends, rooms, chat")
        XCTAssertEqual(profiles.animal(id), Look.animal(forKey: person))
        let friend = Person(id: person, username: "Livia", color: Look.color(forKey: person))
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

    func testANewInstallPlaysOfflineUntilAPlayerIsMade() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        let defaults = TestDefaults.make("fresh")
        let fresh = OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
        XCTAssertFalse(fresh.isOnline(OnlineProfiles.defaultID))
        XCTAssertNil(defaults.object(forKey: "profiles.online"))
        await fresh.goOnline(OnlineProfiles.defaultID)
        XCTAssertTrue(fresh.isOnline(OnlineProfiles.defaultID))
        XCTAssertFalse(OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup()).isOnline(OnlineProfiles.defaultID),
                       "going online without making a player is not kept")
    }

    func testAnEarlierInstallKeepsItsPlayer() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("burrow/v1"), withIntermediateDirectories: true)
        XCTAssertTrue(OnlineProfiles(defaults: TestDefaults.make("earlier"), root: root, p2p: .sampleSetup()).isOnline(OnlineProfiles.defaultID))
        let known = TestDefaults.make("known")
        known.set(try JSONEncoder().encode(["default": OnlineProfiles.Profile(mode: .online, person: "k3x9person")]), forKey: "profiles.online")
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("look-\(UUID().uuidString)")
        XCTAssertTrue(OnlineProfiles(defaults: known, root: other, p2p: .sampleSetup()).isOnline(OnlineProfiles.defaultID))
    }

    func testALocalProfileKeepsItsOwnLook() {
        let profiles = profiles()
        profiles.add("mia", mode: .local, animal: "Fox")
        XCTAssertEqual(profiles.lookKey("mia"), "mia")
        XCTAssertEqual(profiles.color("mia"), Look.color(forKey: "mia"))
        XCTAssertEqual(profiles.animal("mia"), "Fox")
    }
}

final class AnimalNameTests: XCTestCase {
    func testAnAnimalIsItselfOrAnInitialNeverAnotherAnimal() {
        XCTAssertEqual(AvatarAnimals.look.emoji("cat"), "🐱")
        XCTAssertEqual(AvatarAnimals.look.emoji("lynx"), "🐆")
        XCTAssertEqual(AvatarAnimals.look.emoji("otter"), "🦦")
        XCTAssertNil(AvatarAnimals.look.emoji("zebracorn"))
        let stranger = Person(id: "someone", username: "Kai", avatar: .preset("zebracorn"))
        XCTAssertNil(stranger.avatarEmoji)
        XCTAssertEqual(Person(id: "someone", username: "Kai", avatar: .preset("cat")).avatarEmoji, "🐱")
    }

    func testEveryBurrowAppDrawsTheSameAvatar() {
        XCTAssertEqual(AvatarAnimals.names, Look.defaultAnimals.map(\.name))
        XCTAssertEqual(AvatarAnimals.look.fields.formerAnimal, "nx2a.animal", "the animal chosen before moves to the shared field")
        XCTAssertEqual(AvatarAnimals.look.fields.formerColor, "nx2a.color", "the colour chosen before moves to the shared field")
        let quiet = Person(id: "k3x9person", username: "Kai")
        XCTAssertEqual(quiet.avatarEmoji, Look.defaultAnimals.first { $0.name == Look.animal(forKey: "k3x9person") }?.emoji)
        XCTAssertEqual(Person(id: "someone", username: "Kai", avatar: .preset("Badger")).avatarEmoji, "🦡", "an animal another app offers")
    }
}
