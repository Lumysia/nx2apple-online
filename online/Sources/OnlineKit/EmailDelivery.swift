import Foundation
import BurrowKit
import BurrowModel

/// The chatmail servers email delivery makes this device's address on: the list as the player edits it.
public enum MailRelays {
    public enum Added: Equatable, Sendable {
        case added
        case notAServer
        case already
    }

    /// A server name as typed ("nine.testrun.org", "https://nine.testrun.org/", "me@nine.testrun.org"), lowercased, or nil.
    public static func server(_ text: String) -> String? {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = name.range(of: "://") { name = String(name[scheme.upperBound...]) }
        if let at = name.lastIndex(of: "@") { name = String(name[name.index(after: at)...]) }
        name = String(name.prefix { $0 != "/" && $0 != ":" })
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }) else { return nil }
        return name
    }

    /// The server of an address: the part after "@".
    public static func server(ofAddress address: String?) -> String? {
        guard let address, let at = address.lastIndex(of: "@") else { return nil }
        let name = address[address.index(after: at)...]
        return name.isEmpty ? nil : String(name)
    }

    public static func adding(_ text: String, to list: [String]) -> (Added, [String]) {
        guard let name = server(text) else { return (.notAServer, list) }
        guard !list.contains(name) else { return (.already, list) }
        return (.added, list + [name])
    }

    /// Without the server, keeping at least one: with none there is no address to be mailed at.
    public static func removing(_ name: String, from list: [String]) -> [String] {
        guard canRemove(from: list) else { return list }
        return list.filter { $0 != name }
    }

    public static func canRemove(from list: [String]) -> Bool { list.count > 1 }

    public static func usesDefaults(_ list: [String], defaults: [String]) -> Bool { Set(list) == Set(defaults) }
}

extension P2PFriends {
    public static let mailCheckEvery: Duration = .seconds(3)

    /// Keeps `mailStatus` current while a page shows it: the state changes without an event.
    public func watchMail() async {
        while !Task.isCancelled {
            loadMail()
            try? await Task.sleep(for: Self.mailCheckEvery)
        }
    }

    public var mailServers: [String] { mail?.relays ?? [] }
    public var mailDefaults: [String] { defaultMailRelays() }

    public func setMailOn(_ on: Bool) async {
        guard var settings = mail else { return OnlineLog.note("mail", "turn email delivery \(on ? "on" : "off"): no settings read yet") }
        settings.on = on
        await setMail(settings)
    }

    public func addMailServer(_ text: String) async -> MailRelays.Added {
        guard var settings = mail else {
            OnlineLog.note("mail", "add an email server: no settings read yet")
            return .notAServer
        }
        let (added, list) = MailRelays.adding(text, to: settings.relays)
        guard added == .added else { return added }
        settings.relays = list
        await setMail(settings)
        return .added
    }

    public func removeMailServer(_ name: String) async {
        guard var settings = mail else { return OnlineLog.note("mail", "remove an email server: no settings read yet") }
        guard MailRelays.canRemove(from: settings.relays) else { return OnlineLog.note("mail", "remove \(name): the last email server stays") }
        settings.relays = MailRelays.removing(name, from: settings.relays)
        await setMail(settings)
    }

    public func restoreMailServers() async {
        await setMail(MailSettings(on: mail?.on ?? true, relays: defaultMailRelays(), account: nil))
    }
}
