import Foundation
import BurrowKit

/// One open public room in a game's lobby, as its host describes it.
public struct LobbyListing: Equatable, Sendable, Identifiable {
    public var id: String
    public var places: Int
    public var free: Int
    public var host: String
    public var game: String
    public var note: String
    public var updated: Date

    public init(id: String, places: Int, free: Int, host: String, game: String = "", note: String = "", updated: Date = Date()) {
        self.id = id
        self.places = places
        self.free = free
        self.host = host
        self.game = game
        self.note = note
        self.updated = updated
    }

    public var full: Bool { free <= 0 }
    public var players: Int { places - free }
}

/// What a host puts in its listing: who hosts, the game, a short note. Burrow carries up to 1 KiB, but only a payload of
/// about 750 bytes or less is also listed on the DHT, the way rooms are found where Nostr relays are blocked (mainland China).
struct LobbyPayload: Codable, Equatable {
    var v = 1
    var host: String
    var game: String
    var note: String

    static let limit = 700
    static let noteLimit = 120

    /// The payload's bytes, the note shortened (never the name) until it fits.
    func encoded() -> Data {
        var payload = self
        payload.note = String(payload.note.prefix(Self.noteLimit))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        while true {
            let data = (try? encoder.encode(payload)) ?? Data()
            if data.count <= Self.limit || (payload.note.isEmpty && payload.game.isEmpty) { return data.prefix(Self.limit) }
            if !payload.note.isEmpty { payload.note.removeLast() } else { payload.game.removeLast() }
        }
    }

    static func read(_ data: Data) -> LobbyPayload? { try? JSONDecoder().decode(LobbyPayload.self, from: data) }
}

/// Public lobbies: rooms anyone playing the same game (same version, same local play bridge) can find and join, on top of
/// Burrow's public listings. A lobby is watched while it is on screen.
extension P2PFriends {
    /// The lobby's topic: players only meet others who run the same game version over the same bridge.
    nonisolated static func lobbyTopic(titleID: String, version: String) -> Data {
        Data("nx2a-online:\(titleID.uppercased()):\(version):vlan\(VlanBridge.protocolVersion)".utf8)
    }

    /// Starts listing the game's public rooms into `lobby` (and stops the one watched before).
    public func watchLobby(titleID: String, version: String) async {
        stopWatchingLobby()
        await open()
        guard let burrow else { notice = .unreachable; return }
        do {
            let watch = try burrow.publicWatch(topic: Self.lobbyTopic(titleID: titleID, version: version))
            lobbyWatch = watch
            lobbyWatching = true
            lobbyPump = Task { [weak self] in
                while let change = await watch.next() {
                    guard let self, self.lobbyWatch === watch else { return }
                    self.lobbyChanged(change)
                }
            }
        } catch {
            notice = .friends(Self.reason(error))
        }
    }

    public func stopWatchingLobby() {
        lobbyPump?.cancel()
        lobbyPump = nil
        lobbyWatch?.close()
        lobbyWatch = nil
        lobbyWatching = false
        lobby = []
        lobbyTickets = [:]
    }

    /// Opens a public room for the game, listed in its lobby with `places` places (the host's included).
    @discardableResult
    public func hostPublicRoom(titleID: String, version: String, game: String = "", places: Int, note: String = "") async -> Bool {
        let titleID = titleID.uppercased()
        return await roomWork(.opening(titleID: titleID)) {
            await open()
            if phase == .needsSetup { return roomFailed(.needsPlayer, "open public \(titleID): no online player yet") }
            guard let burrow else { return roomFailed(.unreachable, "open public \(titleID): \(notOpenReason)") }
            await switchRoom()
            let seats = UInt16(RoomPlaces.clamped(places))
            let payload = LobbyPayload(host: name, game: game, note: note.trimmingCharacters(in: .whitespacesAndNewlines)).encoded()
            do {
                let opened = try await burrow.publicHost(topic: Self.lobbyTopic(titleID: titleID, version: version), places: seats,
                                                         payload: payload, name: name)
                var room = OnlineRoom(titleID: titleID, code: "", hosting: true, players: 0)
                room.isPublic = true
                try attach(opened, room)
                bridge?.say("opened a public room for \(seats) players")
                var presence = OnlinePresence.playing(titleID, game: game)
                presence.version = version
                await share(presence, friends: nil)
                notice = nil
                return true
            } catch {
                return roomFailed(.friends(Self.reason(error)), "open public \(titleID): \(Self.reason(error))")
            }
        }
    }

    @discardableResult
    public func joinPublicRoom(_ listing: LobbyListing, titleID: String) async -> Bool {
        let titleID = titleID.uppercased()
        guard let ticket = lobbyTickets[listing.id] else { return roomFailed(.noRoom, "join public \(titleID): the listing is gone") }
        guard !listing.full else { return roomFailed(.noRoom, "join public \(titleID): the room is full") }
        return await roomWork(.joining(titleID: titleID)) {
            await open()
            if phase == .needsSetup { return roomFailed(.needsPlayer, "join public \(titleID): no online player yet") }
            guard let burrow else { return roomFailed(.unreachable, "join public \(titleID): \(notOpenReason)") }
            await switchRoom()
            do {
                let joined = try await burrow.publicJoin(listing: ticket, name: name)
                var room = OnlineRoom(titleID: titleID, code: "", hosting: false, players: 1)
                room.isPublic = true
                try attach(joined, room)
                bridge?.say("joined a public room hosted by \(listing.host)")
                notice = nil
                return true
            } catch {
                return roomFailed(.noRoom, "join public \(titleID): \(Self.reason(error))")
            }
        }
    }

    func lobbyChanged(_ change: BurrowLobbyChange) {
        switch change {
        case .listed(let listing):
            lobbyTickets[listing.id] = listing
            let read = LobbyPayload.read(listing.payload)
            let entry = LobbyListing(id: listing.id, places: Int(listing.places), free: Int(listing.free), host: read?.host ?? "",
                                     game: read?.game ?? "", note: read?.note ?? "",
                                     updated: Date(timeIntervalSince1970: TimeInterval(listing.updated) / ChatMessage.timeScale(listing.updated)))
            var list = lobby.filter { $0.id != listing.id }
            list.append(entry)
            lobby = Self.sortedLobby(list)
        case .gone(let id):
            lobbyTickets[id] = nil
            lobby.removeAll { $0.id == id }
        }
    }

    /// Rooms with places first, then the most players (a game is about to start), then the newest.
    nonisolated static func sortedLobby(_ list: [LobbyListing]) -> [LobbyListing] {
        list.sorted { a, b in
            if a.full != b.full { return !a.full }
            if a.players != b.players { return a.players > b.players }
            return a.updated > b.updated
        }
    }
}
