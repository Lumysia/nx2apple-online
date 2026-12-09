import XCTest
@testable import NXOnline
import OnlineKit

@MainActor final class OnlineSettingsFlowTests: XCTestCase {
    func testTheOnlineSettingsOpenFromTheGearOrMyProfileAndLeaveForAnythingElse() {
        let navigation = OnlineNavigation()
        navigation.adding = true
        navigation.groupPage = "group-kart"
        navigation.openSettings()
        XCTAssertTrue(navigation.settings, "the Friends gear and the My profile row open the same page")
        XCTAssertFalse(navigation.adding)
        XCTAssertNil(navigation.groupPage)
        navigation.openChat(with: "mio")
        XCTAssertFalse(navigation.settings, "opening a chat leaves the settings")
        navigation.openSettings()
        navigation.openProfile(OnlinePlayer(key: .p2p("mio"), username: "Mio"))
        XCTAssertFalse(navigation.settings, "opening a profile leaves the settings")
    }
}
