import XCTest
@testable import NXOnline
import BurrowModel
@testable import OnlineKit

@MainActor final class SavedMessagesFlowTests: XCTestCase {
    func testSavedMessagesOpenFromItsOwnRowAndNeverShowAsAStranger() throws {
        let friends = OnlineFriends.sample()
        let saved = try XCTUnwrap(friends.p2p.savedMessages, "a player always has Saved messages")
        XCTAssertTrue(friends.p2p.isSavedMessages(saved))
        let note = ChatMessage(id: "n1", seq: 1, author: saved, mine: true, sent: Date(), text: "Raid den seed: 4471")
        friends.p2p.showSample(chats: [saved: [note]], conversations: friends.p2p.chatList + [ChatConversation(person: saved, unread: 0, last: note, muted: false)],
                               groups: [])
        XCTAssertFalse(FriendsPage(friends: friends).strangers.contains(saved), "Saved messages has its own pinned row, not one under Others")
        let navigation = OnlineNavigation()
        navigation.openSettings()
        navigation.openChat(with: saved)
        XCTAssertEqual(navigation.chat, saved)
        XCTAssertFalse(navigation.settings, "opening Saved messages leaves the settings like any chat")
    }
}
