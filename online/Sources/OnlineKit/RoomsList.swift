import Foundation
import BurrowKit
import BurrowModel

/// Where a rooms panel's list comes from: public rooms found on the boards, or rooms the player's friends and other devices host.
public enum RoomsSource: String, Sendable, CaseIterable {
    case publicRooms
    case friends
}

/// One room in a rooms panel, the same shape for either source.
public struct RoomsRow: Identifiable, Equatable, Sendable {
    public enum Way: Equatable, Sendable {
        case listing(LobbyListing)
        case link(String)
    }

    public let id: String
    public let host: String
    public let ownDevice: Bool
    public let game: String
    public let note: String
    public let version: String
    public let players: Int?
    public let places: Int?
    public let compat: Compat?
    public let way: Way

    public var full: Bool {
        guard case .listing(let listing) = way else { return false }
        return listing.full
    }
    public var joinable: Bool { !full && compat != .theyNeedUpdate && compat != .weNeedUpdate }

    init(_ listing: LobbyListing) {
        id = listing.id
        host = listing.host
        ownDevice = false
        game = listing.game
        note = listing.note
        version = listing.version
        players = listing.players
        places = listing.places
        compat = nil
        way = .listing(listing)
    }

    init(_ offer: OpenRoomOffer) {
        id = offer.link
        host = offer.host
        ownDevice = offer.ownDevice
        game = offer.game
        note = ""
        version = offer.version
        players = nil
        places = nil
        compat = offer.compat
        way = .link(offer.link)
    }
}

extension P2PFriends {
    /// The rooms a panel lists for a game; friends' rooms include the games that play with it, as public rooms do.
    public func rooms(_ source: RoomsSource, titleID: String) -> [RoomsRow] {
        switch source {
        case .publicRooms: lobby.map(RoomsRow.init)
        case .friends: roomOffers(titleID: titleID).map(RoomsRow.init)
        }
    }

    /// Joins a listed room and, once in it, starts the game (`play`).
    @discardableResult
    public func join(_ row: RoomsRow, titleID: String, play: (OnlineRoom) -> Void) async -> Bool {
        switch row.way {
        case .listing(let listing):
            return await joinPublic(listing, titleID: titleID, play: play)
        case .link(let link):
            guard await roomOpener.join(link, on: self), let room, room.isFor(titleID) else { return false }
            play(room)
            return true
        }
    }
}
