import Foundation

/// What the room sheet asks for when the player opens a room: private, or public with its places and note.
public struct RoomOpening: Equatable, Sendable {
    public var titleID: String
    public var game: String
    public var version: String?
    public var isPublic: Bool
    public var places: Int
    public var note: String

    public init(titleID: String, game: String, version: String? = nil, isPublic: Bool = false, places: Int = RoomPlaces.usual, note: String = "") {
        self.titleID = titleID
        self.game = game
        self.version = version
        self.isPublic = isPublic
        self.places = places
        self.note = note
    }
}

@MainActor
protocol RoomOpener {
    func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool
    func join(_ link: String, on p2p: P2PFriends) async -> Bool
    func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool
}

struct BurrowRoomOpener: RoomOpener {
    func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool {
        if opening.isPublic, let version = opening.version {
            return await p2p.hostPublicRoom(titleID: opening.titleID, version: version, game: opening.game, places: opening.places, note: opening.note)
        }
        return await p2p.hostRoom(titleID: opening.titleID, game: opening.game)
    }

    func join(_ link: String, on p2p: P2PFriends) async -> Bool {
        await p2p.joinRoom(link)
    }

    func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool {
        await p2p.joinPublicRoom(listing, titleID: titleID)
    }
}

extension P2PFriends {
    /// Opens the room and, once it is open, starts the game in it (`play`): the one way both apps open a room and play.
    /// Nothing starts when the room did not open; `notice` says why.
    @discardableResult
    public func openRoom(_ opening: RoomOpening, play: (OnlineRoom) -> Void) async -> Bool {
        guard await roomOpener.open(opening, on: self), let room, room.isFor(opening.titleID) else { return false }
        play(room)
        return true
    }
}
