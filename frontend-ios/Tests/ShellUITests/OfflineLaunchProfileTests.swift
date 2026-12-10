import Foundation
import OnlineKit
import XCTest
@testable import ShellUI

@MainActor final class OfflineLaunchProfileTests: XCTestCase {
    func testTheShellsOwnSettingsAreTheOnesProfilesFollow() {
        XCTAssertTrue(ProfileSwitch.follows(ShellSettingsStore.current), "the app's store lives in its own suite, not in .standard")
        XCTAssertFalse(ProfileSwitch.follows(ShellSettingsStore(defaults: TestDefaults.make("offline-launch-other"))))
    }

    func testAnOfflineGameGetsTheCurrentPlayersNameAndPicture() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let profiles = OnlineProfiles(defaults: TestDefaults.make("offline-launch"), root: root, p2p: .sampleSetup())
        let players = [ShellPlayerProfile(id: ShellPlayerProfile.defaultID, slot: 1, name: "Kawaii"),
                       ShellPlayerProfile(id: "mio", slot: 2, name: "")]
        XCTAssertEqual(profiles.launchEnvironment(), [:], "before the shell's players are known there is no one to name")
        profiles.update(ProfileSwitch.known(players, defaultName: "Player 1"))
        let environment = profiles.launchEnvironment()
        XCTAssertEqual(environment["DM_ROOM_NICK"], "Kawaii")
        let picture = try XCTUnwrap(environment["DM_ROOM_PICTURE"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: picture))
    }
}
