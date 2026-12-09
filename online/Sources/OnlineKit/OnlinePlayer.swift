import Foundation

public struct OnlinePresence: Equatable, Sendable {
    public enum Status: Int, Sendable {
        case offline = 0, online = 1, playing = 2
    }

    public var status: Status
    public var titleID: String
    public var game: String
    public var version: String
    public var detail: String
    public var room: String?

    public init(status: Status, titleID: String = "", game: String = "", version: String = "", detail: String = "", room: String? = nil) {
        self.status = status
        self.titleID = titleID
        self.game = game
        self.version = version
        self.detail = detail
        self.room = room
    }

    /// Playing this game, with the name and version the player's library has for it.
    @MainActor public static func playing(_ titleID: String, game: String = "") -> OnlinePresence {
        let known = OnlineLibrary.game(titleID)
        let name = game.isEmpty ? known?.name ?? "" : game
        return OnlinePresence(status: .playing, titleID: titleID.uppercased(), game: name, version: known?.version ?? "")
    }

    public static let offline = OnlinePresence(status: .offline)
}

public enum PlayerKey: Hashable, Sendable {
    case p2p(String)

    public var p2p: String? {
        if case .p2p(let id) = self { id } else { nil }
    }

    public var tag: String {
        switch self {
        case .p2p(let id): "p\(id)"
        }
    }
}

public struct OnlinePlayer: Identifiable, Equatable, Sendable {
    public var key: PlayerKey
    public var username: String
    public var name: String
    public var friendCode: String
    public var color: String?
    public var presence: OnlinePresence
    public var favorite: Bool
    public var since: Date?
    public var avatar: OnlineAvatar?
    public var muted = false
    /// The name this player gave the friend, shown instead of the friend's own (Burrow friends only).
    public var nickname = ""
    /// When one of the friend's devices was last connected to this one (now while connected); nil if never.
    public var lastSeen: Date?

    public init(key: PlayerKey, username: String, name: String = "", friendCode: String = "", color: String? = nil,
                presence: OnlinePresence = .offline, favorite: Bool = false, since: Date? = nil, avatar: OnlineAvatar? = nil) {
        self.key = key
        self.username = username
        self.name = name
        self.friendCode = friendCode
        self.color = color
        self.presence = presence
        self.favorite = favorite
        self.since = since
        self.avatar = avatar
    }

    public var id: PlayerKey { key }
    public var displayName: String { nickname.isEmpty ? ownName : nickname }
    /// The name the player goes by themselves.
    public var ownName: String { name.isEmpty ? username : name }
}

public struct FriendList: Equatable, Sendable {
    public var friends: [OnlinePlayer]
    public var requests: [OnlinePlayer]
    public var sent: [OnlinePlayer]

    public init(friends: [OnlinePlayer] = [], requests: [OnlinePlayer] = [], sent: [OnlinePlayer] = []) {
        self.friends = friends
        self.requests = requests
        self.sent = sent
    }

    public var sortedFriends: [OnlinePlayer] {
        friends.sorted {
            if $0.favorite != $1.favorite { return $0.favorite }
            if $0.presence.status != $1.presence.status { return $0.presence.status.rawValue > $1.presence.status.rawValue }
            return $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
        }
    }
}
