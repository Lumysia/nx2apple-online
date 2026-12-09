import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXModel
@testable import NXLauncher
@testable import NXOnline
import OnlineKit

@MainActor final class ProfileSyncTests: XCTestCase {
    private func stores(current: String? = nil, ask: Bool = false, setUp: (PlayerProfileStore) -> Void = { _ in })
        -> (ProfileSync, PlayerProfileStore, OnlineProfiles) {
        let defaults = TestDefaults.make("profile-sync")
        if let current { defaults.set(current, forKey: "profiles.current") }
        defaults.set(ask, forKey: "profiles.askAtLaunch")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("profile-sync-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("burrow/v1"), withIntermediateDirectories: true)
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

    func testTheSwitcherDrawsInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let (sync, players, _) = stores { _ = $0.create(name: "Mia"); _ = $0.create(name: "Kai") }
        for lang in Lang.all {
            let png = try XCTUnwrap(FriendsCaptureTests.png(ProfileSheet(sync: sync, players: players).background(DS.Color.background).launcherAppearance(),
                                                            loc: Localizer(lang), size: CGSize(width: 680, height: 520)), lang.code)
            XCTAssertGreaterThan(png.count, 5_000, "the switcher draws in \(lang.code)")
            if let folder { try png.write(to: folder.appendingPathComponent("profiles-switcher-\(lang.code).png")) }
        }
    }

    func testBackStepsOutOneLevelAtATime() {
        let (sync, _, _) = stores()
        sync.openSwitcher()
        sync.page = .confirmRemove("mia")
        sync.back()
        XCTAssertEqual(sync.page, .pick)
        sync.back()
        XCTAssertFalse(sync.switcherOpen)
        sync.openEditor()
        XCTAssertEqual(sync.page, .edit(sync.profiles.current))
        sync.back()
        XCTAssertFalse(sync.switcherOpen, "the editor opens from My profile and goes back there")
    }

    // One name and one picture per profile: the top-bar button (players' name, profile picture) and Friends (the online
    // player) read the same record once the online player is known.
    func testAnOnlineProfileTakesItsOnlinePlayersNameAndPicture() async {
        let (sync, players, profiles) = stores()
        defer { withExtendedLifetime(sync) {} }   // the sync renames through weak references
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])
        profiles.adoptOnline(name: "Livia", picture: jpeg, animal: nil)
        await settle()
        XCTAssertEqual(players.displayName(players.active), "Livia")
        XCTAssertEqual(profiles.known.first?.name, "Livia")
        XCTAssertEqual(profiles.picture(OnlineProfiles.defaultID).flatMap { try? Data(contentsOf: $0) }, jpeg)

        profiles.adoptOnline(name: "Livia", picture: nil, animal: "Otter")
        XCTAssertNil(profiles.picture(OnlineProfiles.defaultID))
        XCTAssertEqual(profiles.animal(OnlineProfiles.defaultID), "Otter")
    }

    func testALocalOnlyProfileKeepsItsOwnNameAndPicture() async {
        let (sync, players, profiles) = stores()
        XCTAssertTrue(sync.create(name: "Mia", online: false, animal: "Fox", photo: nil))
        await settle()
        profiles.adoptOnline(name: "Livia", picture: nil, animal: "Otter")
        await settle()
        XCTAssertEqual(players.displayName(players.active), "Mia")
        XCTAssertEqual(profiles.animal("mia"), "Fox")
    }

    func testAnEditWhileAnotherProfilePlaysWaitsForItsPlayer() async {
        let (sync, _, profiles) = stores()
        XCTAssertTrue(sync.create(name: "Kai", online: true, animal: "Fox", photo: nil))
        await settle()
        sync.select(OnlineProfiles.defaultID)
        await settle()
        sync.rename("kai", to: "Kaito")
        profiles.choosePicture("kai", animal: "Owl", photo: nil)
        XCTAssertEqual(profiles.profiles["kai"]?.pendingName, "Kaito")
        XCTAssertEqual(profiles.profiles["kai"]?.pendingPicture, true)
    }
}
