import Foundation

/// A game as the player's own library knows it: the name in the player's language (from the game's control data) and the
/// version of the build that plays.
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

/// The app's library, asked by title id. The app connects it once (the launcher on the Mac, the shell on the iPhone);
/// presence sends a game's name and version from it, and a friend's game is shown by the name the player's library has.
@MainActor
public enum OnlineLibrary {
    public static var lookup: (String) -> OnlineGameInfo? = { _ in nil }

    public static func game(_ titleID: String) -> OnlineGameInfo? {
        let id = titleID.trimmingCharacters(in: .whitespaces).uppercased()
        return id.isEmpty ? nil : lookup(id)
    }

    /// The game in the player's library that plays in a room for this title: the title itself, else its pair.
    public static func owned(for titleID: String) -> OnlineGameInfo? {
        if let same = game(titleID) { return same }
        let id = OnlineTitles.key(titleID)
        return OnlineTitles.pairs.first { $0.contains(id) }?.lazy.filter { $0 != id }.compactMap { lookup($0) }.first
    }

    /// The name to show for a game someone plays: the player's own library first, else the name they sent. Never the raw id:
    /// empty when neither knows it.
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

/// How a game travels in Burrow's presence: its name, and its version after a unit separator when known.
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
