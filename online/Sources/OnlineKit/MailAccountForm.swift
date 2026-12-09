import Foundation
import BurrowKit
import BurrowModel

/// The player's own IMAP/SMTP account as the settings form holds it: text as typed, read into a `MailAccount` when valid.
public struct MailAccountForm: Equatable {
    public var address = ""
    public var login = ""
    public var password = ""
    public var imapHost = ""
    public var imapPort = "993"
    public var imapSecurity: MailSecurity = .tls
    public var smtpHost = ""
    public var smtpPort = "465"
    public var smtpSecurity: MailSecurity = .tls
    /// The address and login of the saved account: only for them does an empty password keep the saved one.
    public private(set) var saved: Saved?

    public struct Saved: Equatable, Sendable {
        public var address: String
        public var login: String
    }

    public enum Problem: Equatable, Sendable {
        case address
        case imapHost
        case imapPort
        case smtpHost
        case smtpPort
        case password
    }

    public init() {}

    /// The saved account, its password left empty: an empty password keeps the saved one.
    public init(_ account: MailAccount) {
        address = account.address
        login = account.login
        imapHost = account.imap.host
        imapPort = String(account.imap.port)
        imapSecurity = account.imap.security
        smtpHost = account.smtp.host
        smtpPort = String(account.smtp.port)
        smtpSecurity = account.smtp.security
        saved = Saved(address: account.address, login: account.login)
    }

    /// The first field that is not right, or nil.
    public var problem: Problem? {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard address.contains("@"), MailRelays.server(ofAddress: address).flatMap(MailRelays.server) != nil else { return .address }
        guard MailRelays.server(imapHost) != nil else { return .imapHost }
        guard Self.port(imapPort) != nil else { return .imapPort }
        guard MailRelays.server(smtpHost) != nil else { return .smtpHost }
        guard Self.port(smtpPort) != nil else { return .smtpPort }
        guard !password.isEmpty || keepsSavedPassword else { return .password }
        return nil
    }

    /// An empty password keeps the saved one only for the same address (any case) and login.
    public var keepsSavedPassword: Bool {
        guard let saved else { return false }
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let login = login.trimmingCharacters(in: .whitespacesAndNewlines)
        return address.lowercased() == saved.address.lowercased() && (login.isEmpty ? address : login) == saved.login
    }

    /// The account to save; the login is the address when left empty.
    public var account: MailAccount? {
        guard problem == nil, let imapHost = MailRelays.server(imapHost), let smtpHost = MailRelays.server(smtpHost),
              let imapPort = Self.port(imapPort), let smtpPort = Self.port(smtpPort) else { return nil }
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let login = login.trimmingCharacters(in: .whitespacesAndNewlines)
        return MailAccount(address: address, login: login.isEmpty ? address : login, password: password,
                           imap: MailServer(host: imapHost, port: imapPort, security: imapSecurity),
                           smtp: MailServer(host: smtpHost, port: smtpPort, security: smtpSecurity))
    }

    /// Fills the servers from the address when they are still empty: most providers serve mail at their own domain.
    public mutating func suggestServers() {
        guard let domain = MailRelays.server(ofAddress: address.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap(MailRelays.server) else { return }
        if imapHost.isEmpty { imapHost = domain }
        if smtpHost.isEmpty { smtpHost = domain }
    }

    static func port(_ text: String) -> UInt16? {
        guard let port = UInt16(text.trimmingCharacters(in: .whitespaces)), port > 0 else { return nil }
        return port
    }
}

extension P2PFriends {
    /// Email goes through the player's own account instead of a chatmail server.
    @discardableResult
    public func useMailAccount(_ form: MailAccountForm) async -> Bool {
        guard let account = form.account else {
            OnlineLog.note("mail", "own account: \(String(describing: form.problem)) is not right, nothing saved")
            return false
        }
        guard var settings = mail else {
            OnlineLog.note("mail", "own account: no settings read yet")
            return false
        }
        settings.account = account
        await setMail(settings)
        return true
    }

    /// Back to the chatmail servers.
    public func stopUsingMailAccount() async {
        guard var settings = mail, settings.account != nil else { return OnlineLog.note("mail", "own account: none in use") }
        settings.account = nil
        await setMail(settings)
    }
}
