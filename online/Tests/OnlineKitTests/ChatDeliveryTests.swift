import XCTest
import BurrowKit
@testable import OnlineKit

/// A sent message shows a clock while only this device has it, then that it is on its way once a common friend, another own
/// device or a mailbox holds it for the friend, then a tick once the friend has it.
@MainActor final class ChatDeliveryTests: XCTestCase {
    func testASentMessageGoesFromWaitingToHeldToDelivered() {
        let friends = P2PFriends(showing: OnlinePlayer(key: .p2p("me"), username: "me"))
        let mine = ChatMessage(id: "0102", seq: 1, author: "me", mine: true, sent: Date(), text: "hi", delivered: false)
        friends.chats["mio"] = [mine]
        friends.chatList = [ChatConversation(person: "mio", unread: 0, last: mine, muted: false)]
        XCTAssertEqual(friends.chats["mio"]?.first?.delivery, .waiting)

        friends.chatHeld(for: "mio", ids: [Data([1, 2])])
        XCTAssertEqual(friends.chats["mio"]?.first?.delivery, .held)
        XCTAssertEqual(friends.chatList.first?.last?.delivery, .held, "the list's preview too")

        friends.chatDelivered(to: "mio", ids: [Data([1, 2])])
        XCTAssertEqual(friends.chats["mio"]?.first?.delivery, .delivered)
        XCTAssertEqual(friends.chatList.first?.last?.delivery, .delivered)
    }

    func testAHeldMarkForAnotherMessageChangesNothing() {
        let friends = P2PFriends(showing: OnlinePlayer(key: .p2p("me"), username: "me"))
        friends.chats["mio"] = [ChatMessage(id: "0102", seq: 1, author: "me", mine: true, sent: Date(), text: "hi", delivered: false)]
        friends.chatHeld(for: "mio", ids: [Data([9, 9])])
        XCTAssertEqual(friends.chats["mio"]?.first?.delivery, .waiting)
    }

    func testAStoredEntryKeepsItsHeldMark() {
        let entry = InboxEntry(seq: 1, id: Data([1, 2]), kind: .direct, author: "me", mine: true, sent: 1_700_000_000_000,
                               received: 1_700_000_000_000, text: "hi", replyTo: nil, attachments: [], delivered: false,
                               edited: nil, retracted: false, held: true)
        XCTAssertEqual(ChatMessage(entry).delivery, .held)
    }

    func testEachStateHasItsOwnSymbol() {
        XCTAssertEqual(Set([ChatMessage.Delivery.waiting, .held, .delivered].map(\.symbol)).count, 3)
    }
}
