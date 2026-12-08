import XCTest
@testable import OnlineKit

@MainActor final class ProfileNameTests: XCTestCase {
    private let first = OnlineProfiles.defaultID

    private func profiles(current: String? = nil, defaults: UserDefaults? = nil) -> OnlineProfiles {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("name-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("burrow/v1"), withIntermediateDirectories: true)
        let defaults = defaults ?? TestDefaults.make("name")
        if let current { defaults.set(current, forKey: "profiles.current") }
        return OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
    }

    func testAnOnlineProfileNamedPlayer1ReadsItsOnlineName() {
        let profiles = profiles()
        profiles.update([.init(id: first, slot: 1, name: "Player 1")])
        XCTAssertEqual(profiles.shownName(first, launcher: "Player 1"), "Player 1")

        profiles.adoptOnline(name: "Haru", picture: nil, animal: nil)

        XCTAssertEqual(profiles.shownName(first, launcher: "Player 1"), "Haru")
        XCTAssertEqual(profiles.shownName(first, launcher: ""), "Haru")
    }

    func testTheOnlineNameHoldsWhenTheLauncherKeepsItsOwn() {
        let profiles = profiles()
        profiles.update([.init(id: first, slot: 1, name: "Player 1")])
        var asked: [String] = []
        profiles.renamePlayer = { _, name in asked.append(name) }

        profiles.adoptOnline(name: "Haru", picture: nil, animal: nil)

        XCTAssertEqual(asked, ["Haru"])
        XCTAssertEqual(profiles.known.first?.name, "Player 1")
        XCTAssertEqual(profiles.shownName(first, launcher: "Player 1"), "Haru")
    }

    func testTheOnlineNameSurvivesARestart() {
        let defaults = TestDefaults.make("name-restart")
        profiles(defaults: defaults).adoptOnline(name: "Haru", picture: nil, animal: nil)

        XCTAssertEqual(profiles(defaults: defaults).shownName(first, launcher: ""), "Haru")
    }

    func testAProfileSavedBeforeNamesHasNoOnlineNameYet() throws {
        let defaults = TestDefaults.make("name-old")
        defaults.set(try JSONEncoder().encode([first: ["mode": "online"]]), forKey: "profiles.online")

        XCTAssertEqual(profiles(defaults: defaults).shownName(first, launcher: "Mia"), "Mia")
    }

    func testALocalOnlyProfileKeepsTheLaunchersName() {
        let profiles = profiles(current: "mia")
        profiles.add("mia", mode: .local)

        profiles.adoptOnline(name: "Haru", picture: nil, animal: nil)

        XCTAssertEqual(profiles.shownName("mia", launcher: "Mia"), "Mia")
    }

    func testAnEditShowsAtOnceWhileAnotherProfilePlays() {
        let profiles = profiles()
        profiles.add("kai", mode: .online)

        profiles.renamed("kai", to: "Kaito")

        XCTAssertEqual(profiles.shownName("kai", launcher: "Kai"), "Kaito")
    }
}
