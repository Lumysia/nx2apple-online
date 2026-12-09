import Foundation

public struct OnlineGameInfo: Equatable, Sendable {
    public var titleID: String
    public var name: String
    public var version: String
    /// The local communication ids of its control data (`OnlineTitles.communicationIDs(nacp:)`): the games it plays with.
    public var communicationIDs: [String]
    public var icon: URL?

    public init(titleID: String, name: String, version: String = "", communicationIDs: [String] = [], icon: URL? = nil) {
        self.titleID = titleID.uppercased()
        self.name = name
        self.version = version
        self.communicationIDs = communicationIDs.map { $0.uppercased() }
        self.icon = icon
    }
}

@MainActor
public enum OnlineLibrary {
    public static var lookup: (String) -> OnlineGameInfo? = { _ in nil }
    /// Every game in the library, for a room of a title the player does not have but plays with.
    public static var all: () -> [OnlineGameInfo] = { [] }

    public static func game(_ titleID: String) -> OnlineGameInfo? {
        let id = titleID.trimmingCharacters(in: .whitespaces).uppercased()
        return id.isEmpty ? nil : lookup(id)
    }

    public static func owned(for titleID: String) -> OnlineGameInfo? {
        if let same = game(titleID) { return same }
        return all().first { OnlineTitles.playTogether($0.titleID, titleID) }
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

    static func encode(name: String, version: String, ids: [String] = []) -> String {
        var parts = [name]
        if !version.isEmpty || !ids.isEmpty { parts.append(version) }
        if !ids.isEmpty { parts.append(ids.joined(separator: ",")) }
        return parts.joined(separator: String(separator))
    }

    static func join(_ titleID: String, _ game: String) -> String { titleID.uppercased() + String(separator) + game }

    static func split(_ text: String) -> (titleID: String, game: String) {
        let parts = text.split(separator: separator, maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return (parts[0].uppercased(), parts.count > 1 ? parts[1] : "")
    }

    static func decode(_ text: String) -> (name: String, version: String, ids: [String]) {
        let parts = text.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        let ids = parts.count > 2 ? parts[2].split(separator: ",").map(String.init) : []
        return (parts.first ?? "", parts.count > 1 ? parts[1] : "", ids)
    }
}
