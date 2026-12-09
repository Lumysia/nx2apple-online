import OnlineKit
import Testing
@testable import ShellUI

@MainActor struct OnlinePresenceTextTests {
    @Test func aFriendsGameShowsByTheNameTheySentWhenThisDeviceDoesNotHaveIt() {
        let saved = OnlineLibrary.lookup
        defer { OnlineLibrary.lookup = saved }
        OnlineLibrary.lookup = { _ in nil }
        let presence = OnlinePresence(status: .playing, titleID: "01008F6008C5E000", game: "Pokémon Violet", version: "3.0.1")
        #expect(presence.text.contains("Pokémon Violet"))
        #expect(!OnlinePresence(status: .playing, titleID: "01008F6008C5E000").text.contains("01008F6008C5E000"))
    }
}
