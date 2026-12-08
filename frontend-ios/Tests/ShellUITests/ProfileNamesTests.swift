import OnlineKit
import XCTest
@testable import ShellUI

@MainActor final class ProfileNamesTests: XCTestCase {
    private func profiles() -> OnlineProfiles {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("names-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: root.appendingPathComponent("burrow/v1"), withIntermediateDirectories: true)
        return OnlineProfiles(defaults: TestDefaults.make("profile-names"), root: root, p2p: .sampleSetup())
    }

    func testTheProfilesListReadsTheOnlineNameOfAnOnlineProfile() {
        let profiles = profiles()
        let list = [ShellPlayerProfile(id: ShellPlayerProfile.defaultID, slot: 1, name: ""),
                    ShellPlayerProfile(id: "mia", slot: 2, name: "Mia")]
        profiles.add("mia", mode: .local)
        XCTAssertEqual(list.map { profiles.name(of: $0) }, ["Player 1", "Mia"])

        profiles.adoptOnline(name: "Haru", picture: nil, animal: nil)

        XCTAssertEqual(list.map { profiles.name(of: $0) }, ["Haru", "Mia"])
        XCTAssertEqual(profiles.name(of: nil), "Haru")
    }
}
