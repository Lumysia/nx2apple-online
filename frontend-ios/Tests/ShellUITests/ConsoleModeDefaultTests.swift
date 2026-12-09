import XCTest
@testable import ShellUI

/// A phone plays in handheld mode unless the game's own setting says otherwise (GameSettingsStore: game > shell > built-in);
/// an iPad, a TV and a Mac keep the game's default, docked.
final class ConsoleModeDefaultTests: XCTestCase {
    private func store(phone: Bool) -> ShellSettingsStore {
        let suite = "ConsoleModeDefaultTests.\(UUID().uuidString)"
        let s = ShellSettingsStore(defaults: UserDefaults(suiteName: suite)!)
        s.handheldByDefault = phone
        return s
    }

    func testAPhoneDefaultsToHandheld() {
        XCTAssertEqual(store(phone: true).gameDefaults["DM_OPMODE"], "0")
    }

    func testAnIPadOrMacKeepsTheGamesDefault() {
        XCTAssertNil(store(phone: false).gameDefaults["DM_OPMODE"])
    }
}
