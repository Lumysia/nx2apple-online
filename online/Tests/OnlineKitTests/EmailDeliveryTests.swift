import XCTest
@testable import OnlineKit

final class EmailDeliveryTests: XCTestCase {
    func testAServerIsReadFromWhatEverThePlayerTypes() {
        XCTAssertEqual(MailRelays.server("nine.testrun.org"), "nine.testrun.org")
        XCTAssertEqual(MailRelays.server("  HTTPS://Nine.TestRun.org/path "), "nine.testrun.org")
        XCTAssertEqual(MailRelays.server("x6i8ru2cf@nine.testrun.org"), "nine.testrun.org")
        XCTAssertEqual(MailRelays.server("chat.example.org:993"), "chat.example.org")
        XCTAssertNil(MailRelays.server("localhost"))
        XCTAssertNil(MailRelays.server("not a server"))
        XCTAssertNil(MailRelays.server("bad..name"))
        XCTAssertEqual(MailRelays.server(ofAddress: "x6i8ru2cf@nine.testrun.org"), "nine.testrun.org", "the status names the server in use")
        XCTAssertNil(MailRelays.server(ofAddress: nil))
    }

    func testTheServerListIsEditedLikeTheRelaysAndKeepsOne() {
        let defaults = ["nine.testrun.org", "chatmail.example"]
        var list = defaults
        XCTAssertTrue(MailRelays.usesDefaults(list, defaults: defaults))
        let typo = MailRelays.adding("not a server", to: list)
        XCTAssertEqual(typo.0, .notAServer)
        XCTAssertEqual(typo.1, list)
        let added = MailRelays.adding("https://mail.lumi.example/", to: list)
        XCTAssertEqual(added.0, .added)
        list = added.1
        XCTAssertEqual(list.last, "mail.lumi.example")
        XCTAssertFalse(MailRelays.usesDefaults(list, defaults: defaults), "an added server shows Restore defaults")
        XCTAssertEqual(MailRelays.adding("MAIL.lumi.example", to: list).0, .already)
        list = MailRelays.removing("nine.testrun.org", from: list)
        list = MailRelays.removing("chatmail.example", from: list)
        XCTAssertEqual(list, ["mail.lumi.example"])
        XCTAssertFalse(MailRelays.canRemove(from: list))
        XCTAssertEqual(MailRelays.removing("mail.lumi.example", from: list), list, "the last server stays: with none there is no address")
    }
}
