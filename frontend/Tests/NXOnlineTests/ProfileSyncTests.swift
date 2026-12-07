import XCTest
@testable import NXCore
@testable import NXModel
@testable import NXOnline
import NextendoKit

@MainActor final class ProfileSyncTests: XCTestCase {
    private func stores(current: String? = nil, ask: Bool = false, setUp: (PlayerProfileStore) -> Void = { _ in })
        -> (ProfileSync, PlayerProfileStore, OnlineProfiles) {
        let defaults = UserDefaults(suiteName: "profile-sync-\(UUID().uuidString)")!
        if let current { defaults.set(current, forKey: "profiles.current") }
        defaults.set(ask, forKey: "profiles.askAtLaunch")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("profile-sync-\(UUID().uuidString)")
        let players = PlayerProfileStore(defaults: defaults, defaultName: { "Player 1" })
        setUp(players)
        let profiles = OnlineProfiles(defaults: defaults, root: root, p2p: .sampleSetup())
        let sync = ProfileSync(profiles: profiles)
        sync.attach(players, localizer: Localizer(Lang.en))
        return (sync, players, profiles)
    }

    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    func testTheLaunchersPlayersAndTheOnlineProfilesStayOneList() async {
        let (sync, players, profiles) = stores()
        XCTAssertEqual(profiles.known, [OnlineProfiles.Known(id: OnlineProfiles.defaultID, slot: 1, name: "Player 1")])

        XCTAssertTrue(sync.create(name: "Mia", online: false, animal: "Fox", photo: nil))
        await settle()
        XCTAssertEqual(players.activeID, "mia")
        XCTAssertEqual(profiles.current, "mia")
        XCTAssertFalse(profiles.isOnline("mia"))
        XCTAssertEqual(profiles.animal("mia"), "Fox")
        XCTAssertEqual(profiles.known.last, OnlineProfiles.Known(id: "mia", slot: 2, name: "Mia"))

        sync.rename("mia", to: "Mila")
        XCTAssertEqual(profiles.known.last?.name, "Mila")

        sync.select(OnlineProfiles.defaultID)
        await settle()
        XCTAssertEqual(profiles.current, OnlineProfiles.defaultID)

        sync.remove("mia")
        await settle()
        XCTAssertEqual(profiles.known.map(\.id), [OnlineProfiles.defaultID])
        XCTAssertNil(profiles.profiles["mia"])
    }

    func testANewOnlineProfilePlaysOnline() async {
        let (sync, _, profiles) = stores()
        XCTAssertTrue(sync.create(name: "Leo", online: true, animal: "Otter", photo: nil))
        await settle()
        XCTAssertEqual(profiles.current, "leo")
        XCTAssertTrue(profiles.currentIsOnline)
        XCTAssertFalse(sync.create(name: "leo", online: true, animal: "Otter", photo: nil), "names stay unique")
    }

    func testAtLaunchTheLauncherPlaysAsTheProfileThatPlayed() {
        let (_, players, _) = stores(current: "mia") { players in
            _ = players.create(name: "Mia")
            players.select(OnlineProfiles.defaultID)
        }
        XCTAssertEqual(players.activeID, "mia")
    }

    func testTheSwitcherOpensAtLaunchOnlyWhenAskedAndThereIsAChoice() {
        XCTAssertFalse(stores(ask: true).0.switcherOpen)
        XCTAssertTrue(stores(ask: true) { _ = $0.create(name: "Mia") }.0.switcherOpen)
        XCTAssertFalse(stores(ask: false) { _ = $0.create(name: "Mia") }.0.switcherOpen)
    }

    func testBackStepsOutOneLevelAtATime() {
        let (sync, _, _) = stores()
        sync.openSwitcher()
        sync.page = .confirmRemove("mia")
        sync.back()
        XCTAssertEqual(sync.page, .edit("mia"))
        sync.back()
        XCTAssertEqual(sync.page, .manage)
        sync.back()
        XCTAssertEqual(sync.page, .pick)
        sync.back()
        XCTAssertFalse(sync.switcherOpen)
    }
}
