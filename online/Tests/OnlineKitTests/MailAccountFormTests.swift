import XCTest
import BurrowKit
@testable import OnlineKit

final class MailAccountFormTests: XCTestCase {
    func testTheFormSaysWhichFieldIsWrongThenGivesTheAccount() throws {
        var form = MailAccountForm()
        XCTAssertEqual(form.problem, .address)
        form.address = "lumi@mail.example.org"
        form.suggestServers()
        XCTAssertEqual([form.imapHost, form.smtpHost], ["mail.example.org", "mail.example.org"], "the servers start from the address")
        form.imapPort = "99999"
        XCTAssertEqual(form.problem, .imapPort)
        form.imapPort = "993"
        form.smtpHost = "not a host"
        XCTAssertEqual(form.problem, .smtpHost)
        form.smtpHost = "smtp.example.org"
        form.smtpSecurity = .startTls
        form.smtpPort = "587"
        XCTAssertEqual(form.problem, .password)
        form.password = "secret"
        XCTAssertNil(form.problem)
        let account = try XCTUnwrap(form.account)
        XCTAssertEqual(account.login, "lumi@mail.example.org", "an empty login is the address")
        XCTAssertEqual(account.imap, MailServer(host: "mail.example.org", port: 993, security: .tls))
        XCTAssertEqual(account.smtp, MailServer(host: "smtp.example.org", port: 587, security: .startTls))
        XCTAssertEqual(account.password, "secret")
    }

    func testASavedAccountOpensWithAnEmptyPasswordSoSavingKeepsIt() throws {
        let saved = MailAccount(address: "lumi@mail.example.org", login: "lumi", password: "",
                                imap: MailServer(host: "imap.example.org", port: 143, security: .startTls),
                                smtp: MailServer(host: "smtp.example.org", port: 465, security: .tls))
        let form = MailAccountForm(saved)
        XCTAssertEqual(form.password, "")
        XCTAssertEqual(form.imapPort, "143")
        XCTAssertEqual(try XCTUnwrap(form.account), saved, "saving it unchanged sends the empty password that keeps the saved one")
        var moved = form
        moved.address = "LUMI@mail.example.org"
        XCTAssertNil(moved.problem, "the same address in another case keeps the password")
        moved.address = "other@mail.example.org"
        XCTAssertEqual(moved.problem, .password, "a new address needs its password")
        moved.password = "secret"
        XCTAssertNil(moved.problem)
        var relogged = form
        relogged.login = "someone"
        XCTAssertEqual(relogged.problem, .password, "a new login needs its password")
    }

    func testANewAccountNeedsAPassword() {
        var form = MailAccountForm()
        form.address = "lumi@mail.example.org"
        form.suggestServers()
        XCTAssertEqual(form.problem, .password)
    }
}
