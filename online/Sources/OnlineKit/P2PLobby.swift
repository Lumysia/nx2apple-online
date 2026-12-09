import Foundation
import BurrowKit
import BurrowModel

public struct LobbyListing: Equatable, Sendable, Identifiable {
    public var id: String
    public var places: Int
    public var free: Int
    public var host: String
    public var game: String
    public var note: String
    public var version: String
    public var updated: Date

    public init(id: String, places: Int, free: Int, host: String, game: String = "", note: String = "", version: String = "", updated: Date = Date()) {
        self.id = id
        self.places = places
        self.free = free
        self.host = host
        self.game = game
        self.note = note
        self.version = version
        self.updated = updated
    }

    public var full: Bool { free <= 0 }
    public var players: Int { places - free }
}

struct LobbyPayload: Codable, Equatable {
    var v = 1
    var host: String
    var game: String
    var note: String

    static let limit = 700
    static let noteLimit = 120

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

extension P2PFriends {
    nonisolated static func lobbyTopic(titleID: String, version: String) -> Data {
        Data("nx2a-online:\(titleID.uppercased()):\(version):vlan\(VlanBridge.protocolVersion)".utf8)
    }

    /// The lobby keys of a game: its own title id and every local communication id it lists (OnlineTitles), so games that
    /// play together (Scarlet and Violet) meet in one lobby. Sorted, without repeats.
    static func lobbyKeys(titleID: String) -> [String] {
        Array(Set([OnlineTitles.key(titleID)]).union(OnlineTitles.ids(of: titleID))).filter { !$0.isEmpty }.sorted()
    }

    static func lobbyTopics(titleID: String, version: String) -> [Data] {
        lobbyKeys(titleID: titleID).map { lobbyTopic(titleID: $0, version: version) }
    }

    /// Watches the lobby under every key of the game; a room is listed under all of its game's keys and shows once.
    /// `lobbySearch` says how the search goes until `stopWatchingLobby`.
    public func watchLobby(titleID: String, version: String) async {
        stopWatchingLobby()
        let query = LobbyQuery(titleID: titleID, version: version)
        lobbyQuery = query
        lobbySearch = .searching
        let round = lobbyRound
        let patience = lobbyPatience
        lobbyPumps = [Task { [weak self] in
            try? await Task.sleep(for: patience)
            guard let self, !Task.isCancelled, self.lobbyRound == round else { return }
            self.lobbyWaited = true
            self.updateLobbySearch()
        }]
        let topics = Self.lobbyTopics(titleID: titleID, version: version)
        OnlineLog.note("lobby", "looking for \(titleID) \(version) under \(topics.count) topics")
        let feeds: [LobbyFeed]?
        do {
            feeds = try await lobbyBoards.watch(topics, on: self)
        } catch {
            guard round == lobbyRound else { return }
            OnlineLog.note("lobby", "the search could not start: \(Self.reason(error))")
            stopWatchingLobby()
            notice = .failed(Self.reason(error))
            return
        }
        guard round == lobbyRound else { feeds?.forEach { $0.close() }; return }
        guard let feeds else {
            OnlineLog.note("lobby", "the search could not start: \(notOpenReason)")
            stopWatchingLobby()
            notice = .unreachable
            return
        }
        OnlineLog.note("lobby", "watching \(feeds.count) topics")
        lobbyFeeds = feeds
        lobbyPumps += feeds.map { feed in
            Task { [weak self] in
                while let change = await feed.next() {
                    guard let self, self.lobbyRound == round else { return }
                    self.lobbyChanged(change, version: version)
                }
            }
        }
    }

    /// Starts the search for the watched game again, from an empty list.
    public func refreshLobby() async {
        guard let lobbyQuery else { return }
        await watchLobby(titleID: lobbyQuery.titleID, version: lobbyQuery.version)
    }

    public func stopWatchingLobby() {
        lobbyRound += 1
        lobbyPumps.forEach { $0.cancel() }
        lobbyPumps = []
        lobbyFeeds.forEach { $0.close() }
        lobbyFeeds = []
        lobbyWaited = false
        lobbyQuery = nil
        lobby = []
        lobbyTickets = [:]
        lobbySearch = .off
    }

    /// Joins a listed room and, once in it, starts the game (`play`).
    @discardableResult
    public func joinPublic(_ listing: LobbyListing, titleID: String, play: (OnlineRoom) -> Void) async -> Bool {
        guard await roomOpener.joinPublic(listing, titleID: titleID, on: self), let room, room.isFor(titleID) else { return false }
        play(room)
        return true
    }

    func updateLobbySearch() {
        lobbySearch = LobbySearch.of(watching: lobbyQuery != nil, rooms: lobby.count, waited: lobbyWaited)
    }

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
                let opened = try await burrow.publicHost(topics: Array(Self.lobbyTopics(titleID: titleID, version: version).prefix(8)), places: seats,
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
                return roomFailed(.failed(Self.reason(error)), "open public \(titleID): \(Self.reason(error))")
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
                return roomFailed(Self.notice(error, otherwise: .noRoom), "join public \(titleID): \(Self.reason(error))")
            }
        }
    }

    func lobbyChanged(_ change: BurrowLobbyChange, version: String) {
        switch change {
        case .listed(let listing):
            lobbyTickets[listing.id] = listing
            let read = LobbyPayload.read(listing.payload)
            let entry = LobbyListing(id: listing.id, places: Int(listing.places), free: Int(listing.free), host: read?.host ?? "",
                                     game: read?.game ?? "", note: read?.note ?? "",
                                     version: version, updated: Date(stamp: listing.updated))
            var list = lobby.filter { $0.id != listing.id }
            list.append(entry)
            lobby = Self.sortedLobby(list)
        case .gone(let id):
            lobbyTickets[id] = nil
            lobby.removeAll { $0.id == id }
        }
        updateLobbySearch()
    }

    nonisolated static func sortedLobby(_ list: [LobbyListing]) -> [LobbyListing] {
        list.sorted { a, b in
            if a.full != b.full { return !a.full }
            if a.players != b.players { return a.players > b.players }
            return a.updated > b.updated
        }
    }
}
