import Foundation

public struct OnlineGameInfo: Equatable, Sendable {
    public var titleID: String
    public var name: String
    public var version: String

    public init(titleID: String, name: String, version: String = "") {
        self.titleID = titleID.uppercased()
        self.name = name
        self.version = version
    }
}

@MainActor
public enum OnlineLibrary {
    public static var lookup: (String) -> OnlineGameInfo? = { _ in nil }

    public static func game(_ titleID: String) -> OnlineGameInfo? {
        let id = titleID.trimmingCharacters(in: .whitespaces).uppercased()
        return id.isEmpty ? nil : lookup(id)
    }

    public static func owned(for titleID: String) -> OnlineGameInfo? {
        if let same = game(titleID) { return same }
        let id = OnlineTitles.key(titleID)
        return OnlineTitles.pairs.first { $0.contains(id) }?.lazy.filter { $0 != id }.compactMap { lookup($0) }.first
    }

    public static func name(of presence: OnlinePresence) -> String {
        if let mine = game(presence.titleID)?.name, !mine.isEmpty { return mine }
        return presence.game
    }

    public enum VersionMatch: Equatable, Sendable {
        case same
        case different(theirs: String, mine: String)
        case unknown
    }

    public static func versionMatch(titleID: String, theirs: String) -> VersionMatch {
        guard !theirs.isEmpty, let mine = game(titleID)?.version, !mine.isEmpty else { return .unknown }
        return mine == theirs ? .same : .different(theirs: theirs, mine: mine)
    }
}

enum PresenceGame {
    static let separator: Character = "\u{1F}"

    static func encode(name: String, version: String) -> String {
        version.isEmpty ? name : name + String(separator) + version
    }

    static func decode(_ text: String) -> (name: String, version: String) {
        guard let cut = text.firstIndex(of: separator) else { return (text, "") }
        return (String(text[..<cut]), String(text[text.index(after: cut)...]))
    }
}
