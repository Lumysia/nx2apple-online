import XCTest
@testable import OnlineKit

final class FriendCodeTests: XCTestCase {
    func testATypedCodeIsReadTheWayItIsMeant() {
        XCTAssertEqual(P2PFriends.friendCode("abcd-efgh-jkmn-pqrs"), "ABCD-EFGH-JKMN-PQRS")
        XCTAssertEqual(P2PFriends.friendCode(" abcd efgh jkmn pqrs "), "ABCD-EFGH-JKMN-PQRS")
        XCTAssertEqual(P2PFriends.friendCode("OIL0-0000-0000-0000"), "0110-0000-0000-0000", "O reads as 0, I and L as 1")
        XCTAssertEqual(P2PFriends.friendCode("ａｂｃｄ－ｅｆｇｈ　ＪＫＭＮ－ＰＱＲＳ"), "ABCD-EFGH-JKMN-PQRS", "typed with a full-width keyboard")
        XCTAssertNil(P2PFriends.friendCode("ABCD-EFGH-JKMN"), "too short")
        XCTAssertNil(P2PFriends.friendCode("ABCD-EFGH-JKMN-PQRU"), "U is not in the alphabet")
        XCTAssertNil(P2PFriends.friendCode("4821-0937-5512"), "an old twelve-digit code")
    }
}
