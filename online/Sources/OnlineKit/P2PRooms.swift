import Foundation
import BurrowKit

public struct OnlineRoom: Equatable, Sendable {
    public var titleID: String
    public var code: String
    public var hosting: Bool
    public var players: Int
    public var members: [RoomMember] = []
    /// Listed in the game's public lobby (anyone may join, there is no code or link to share).
    public var isPublic = false

    public init(titleID: String, code: String, hosting: Bool, players: Int, members: [RoomMember] = []) {
        self.titleID = titleID
        self.code = code
        self.hosting = hosting
        self.players = players
        self.members = members
    }

    public var link: String { "nx2a-online://room/\(titleID.uppercased())/\(code)" }
    /// This device's own row (its slot, its link to the host when a guest).
    public var me: RoomMember?
    /// The room's text chat in the host's order, the last lines before joining first. Gone with the room.
    public var lines: [RoomLine] = []

    /// Everyone in the room including this device, the host first, then by slot.
    public var everyone: [RoomMember] {
        (members + (me.map { [$0] } ?? [])).sorted { ($0.host ? 0 : 1, $0.slot) < ($1.host ? 0 : 1, $1.slot) }
    }

    public func isMe(_ member: RoomMember) -> Bool { me?.slot == member.slot }

    public static func read(_ text: String, titleID: String? = nil) -> (titleID: String, code: String)? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = "nx2a-online://room/"
        if text.lowercased().hasPrefix(prefix) {
            let parts = text.dropFirst(prefix.count).split(separator: "/").map(String.init)
            guard parts.count == 2, parts[0].count == 16, UInt64(parts[0], radix: 16) != nil, let code = normalized(parts[1]) else { return nil }
            return (parts[0].uppercased(), code)
        }
        guard let titleID, let code = normalized(text) else { return nil }
        return (titleID.uppercased(), code)
    }

    static func makeCode() -> String {
        let alphabet = Array("23456789ABCDEFGHJKMNPQRSTVWXYZ")
        let letters = (0..<12).map { _ in alphabet.randomElement()! }
        return stride(from: 0, to: 12, by: 4).map { String(letters[$0..<$0 + 4]) }.joined(separator: "-")
    }

    static func normalized(_ code: String) -> String? {
        let letters = code.uppercased().filter { $0.isLetter || $0.isNumber }
        guard letters.count == 12 else { return nil }
        return stride(from: 0, to: 12, by: 4).map { i in String(letters.dropFirst(i).prefix(4)) }.joined(separator: "-")
    }
}

/// A member's link to the room's host (a room is a star through the host): round trip and path, as the QUIC connection
/// measures it on its selected path.
public struct RoomLink: Equatable, Sendable {
    public enum Quality: Sendable { case good, ok, poor }
    public var rttMs: Double
    public var direct: Bool
    /// The relay's host name when relayed (n0's carry the region: "use1-1.relay.n0.iroh.link").
    public var relay: String?

    public init(rttMs: Double, direct: Bool, relay: String?) { self.rttMs = rttMs; self.direct = direct; self.relay = relay }

    init(_ path: BurrowPath) { self.init(rttMs: path.rttMs, direct: path.direct, relay: path.relay) }

    public var quality: Quality { rttMs < 60 ? .good : rttMs < 120 ? .ok : .poor }
    public var milliseconds: Int { Int(rttMs.rounded()) }

    /// The relay's region code from its host name ("use1"), nil when direct or unknown.
    public var region: String? {
        guard !direct, let relay, let first = relay.split(separator: ".").first else { return nil }
        let code = first.split(separator: "-").first.map(String.init) ?? String(first)
        return code.isEmpty ? nil : code
    }

    /// A short place name for the relay region ("EU"), the code itself when it is not one of n0's.
    public var regionLabel: String? {
        guard let region else { return nil }
        switch region.lowercased() {
        case "use1": return "US-E"
        case "usw1": return "US-W"
        case "euc1", "euw1": return "EU"
        case "aps1", "ap1", "apn1": return "AP"
        default: return region.uppercased()
        }
    }
}

/// One line of a room's text chat.
public struct RoomLine: Equatable, Sendable, Identifiable {
    public var id: Int
    public var slot: UInt16
    public var name: String
    public var text: String
    public var sent: Date

    public init(id: Int, slot: UInt16, name: String, text: String, sent: Date) {
        self.id = id
        self.slot = slot
        self.name = name
        self.text = text
        self.sent = sent
    }
}

public struct RoomMember: Equatable, Sendable, Identifiable {
    /// One row per slot: one person can be in a room from two devices.
    public var id: UInt16 { slot }
    public var person: String
    public var name: String
    public var host: Bool
    public var connected: Bool
    public var slot: UInt16
    /// This member's link to the host (nil for the host, or until measured).
    public var link: RoomLink?

    public init(person: String, name: String, host: Bool, connected: Bool, slot: UInt16 = 0) {
        self.person = person
        self.slot = slot
        self.name = name
        self.host = host
        self.connected = connected
    }
}

public enum RoomActivity: Equatable, Sendable {
    case idle
    case opening(titleID: String)
    case joining(titleID: String)

    public var titleID: String? {
        switch self {
        case .idle: nil
        case .opening(let titleID), .joining(let titleID): titleID
        }
    }
}

extension P2PFriends {
    public func room(for titleID: String) -> OnlineRoom? {
        guard let room, room.isFor(titleID) else { return nil }
        return room
    }

    public var roomBusy: Bool { roomActivity != .idle }

    public var invitableRoom: OnlineRoom? {
        guard let room, !room.isPublic, !room.code.isEmpty else { return nil }
        return room
    }

    public func inRoom(link: String) -> Bool {
        guard let room, let read = OnlineRoom.read(link) else { return false }
        return room.titleID == read.titleID && room.code == read.code
    }

    public func joinableRoom(of player: OnlinePlayer) -> String? {
        guard let link = player.presence.room, !link.isEmpty, !inRoom(link: link) else { return nil }
        return link
    }

    func roomWork(_ activity: RoomActivity, _ body: () async -> Bool) async -> Bool {
        guard roomActivity == .idle else {
            OnlineLog.note("rooms", "\(activity) ignored: still \(roomActivity)")
            return false
        }
        roomActivity = activity
        defer { roomActivity = .idle }
        return await body()
    }

    func roomFailed(_ notice: OnlineNotice, _ line: String) -> Bool {
        self.notice = notice
        OnlineLog.note("rooms", line)
        return false
    }

    var notOpenReason: String { offline ? "this profile plays offline" : "the online player is not open (\(phase))" }

    @discardableResult
    public func hostRoom(titleID: String, game: String = "") async -> Bool {
        let titleID = titleID.uppercased()
        return await roomWork(.opening(titleID: titleID)) {
            await open()
            if phase == .needsSetup { return roomFailed(.needsPlayer, "open \(titleID): no online player yet") }
            guard let burrow else { return roomFailed(.unreachable, "open \(titleID): \(notOpenReason)") }
            await switchRoom()
            let code = OnlineRoom.makeCode()
            do {
                let opened = try await burrow.roomHost(name: name, secret: try await roomSecret(topic: titleID, passphrase: code))
                try await burrow.node().publishRoom(topic: titleID, passphrase: code)
                try attach(opened, OnlineRoom(titleID: titleID, code: code, hosting: true, players: 0))
                bridge?.say("opened the room \(code)")
                let feed = OnlinePresenceFeed.shared
                await share(.playing(titleID, game: game), friends: feed.visibility == .playing ? nil : feed.presence(titleID))
                notice = nil
                return true
            } catch {
                return roomFailed(.unreachable, "open \(titleID): \(Self.reason(error))")
            }
        }
    }

    @discardableResult
    public func joinRoom(_ text: String, titleID: String? = nil) async -> Bool {
        guard let read = OnlineRoom.read(text, titleID: titleID) else { return roomFailed(.noRoom, "join: not a room link or code") }
        let link = OnlineRoom(titleID: read.titleID, code: read.code, hosting: false, players: 1).link
        if room?.link == link {
            OnlineLog.note("rooms", "join \(read.titleID): already in this room")
            notice = nil
            return true
        }
        return await roomWork(.joining(titleID: read.titleID)) {
            await open()
            if phase == .needsSetup {
                awaitingPlayer = link
                notice = .needsPlayer
                OnlineLog.note("rooms", "join \(read.titleID): waits for the player to be made")
                NotificationCenter.default.post(name: OnlineLinks.showFriends, object: nil)
                return false
            }
            guard let burrow else { return roomFailed(.unreachable, "join \(read.titleID): \(notOpenReason)") }
            guard let host = await burrow.node().findRoom(topic: read.titleID, passphrase: read.code) else {
                return roomFailed(.noRoom, "join \(read.titleID): no host answers for this room")
            }
            await switchRoom()
            do {
                let joined = try await burrow.roomJoin(host: host, name: name, secret: try await roomSecret(topic: read.titleID, passphrase: read.code))
                try attach(joined, OnlineRoom(titleID: read.titleID, code: read.code, hosting: false, players: 1))
                bridge?.say("joined the room \(read.code)")
                notice = nil
                return true
            } catch {
                return roomFailed(.unreachable, "join \(read.titleID): \(Self.reason(error))")
            }
        }
    }

    /// A game in this room is connected to the room's game server: leaving or closing the room now ends its online play with an error.
    public var gameOnlineInRoom: Bool { (bridge?.gamesOnline ?? 0) > 0 }

    public func leaveRoom() {
        let finish = dropRoom()
        Task { await finish() }
    }

    func switchRoom() async {
        await dropRoom()()
    }

    private func dropRoom() -> @MainActor () async -> Void {
        if let room {
            OnlineLog.note("rooms", "\(room.hosting ? "closing" : "leaving") the \(room.isPublic ? "public " : "")room for \(room.titleID)")
        }
        let hosted = room?.hosting == true
        let opened = openedRoom, wasPublic = room?.isPublic == true
        openedRoom = nil
        publicEvents?.cancel()
        publicEvents = nil
        linkPoller?.cancel()
        linkPoller = nil
        roomKeeper?.cancel()
        roomKeeper = nil
        bridge?.close()
        bridge = nil
        room = nil
        defaults.removeObject(forKey: Self.roomKey)
        if wasPublic { opened?.close() }
        let burrow = wasPublic ? nil : self.burrow
        let restore = hosted ? lastShared.map { (presence: $0, friends: lastSharedWithFriends) } : nil
        return { [weak self] in
            if let burrow { _ = await burrow.roomLeave() }
            if let restore { await self?.share(restore.presence, friends: restore.friends) }
        }
    }

    public enum RoomLaunch: Equatable {
        case none
        case ready([String: String])
        case lost
    }

    public func wantsRoom(titleID: String) -> Bool {
        if let room, room.isFor(titleID) { return true }
        return defaults.stringArray(forKey: Self.roomKey)?.first.map { OnlineTitles.playTogether($0, titleID) } ?? false
    }

    public func roomLaunch(titleID: String) async -> RoomLaunch {
        if let room, room.isFor(titleID) {
            guard let bridge else {
                OnlineLog.note("rooms", "start \(titleID): in the room but its network bridge is gone")
                return .lost
            }
            return .ready(gameEnvironment(bridge))
        }
        guard let kept = defaults.stringArray(forKey: Self.roomKey)?.first, OnlineTitles.playTogether(kept, titleID) else { return .none }
        await open()
        await roomOpenedAgain()
        if let room, room.isFor(titleID), let bridge { return .ready(gameEnvironment(bridge)) }
        defaults.removeObject(forKey: Self.roomKey)
        notice = .roomClosed
        OnlineLog.note("rooms", "start \(titleID): the room kept for this game did not open again")
        return .lost
    }

    public func roomEnvironment(titleID: String) -> [String: String]? {
        guard let room, room.isFor(titleID) else { return nil }
        return bridge.map(gameEnvironment)
    }

    private static let roomKey = "p2p.room"
    private static let roomAliveKey = "p2p.roomAlive"
    /// How long a room outlives an app that ended without leaving it (a crash, iOS stopping the app).
    static let roomKeepFor: TimeInterval = 10 * 60

    /// The player quit the app on purpose: their part of the room ends now (a host closes it for everyone, a member leaves),
    /// and the next start has no room. Waits briefly so the others hear it before the process ends.
    public func leaveRoomForQuit() {
        guard room != nil else { return }
        if room?.isPublic == true {
            leaveRoom()
            return
        }
        defaults.removeObject(forKey: Self.roomKey)
        defaults.removeObject(forKey: Self.roomAliveKey)
        let burrow = self.burrow
        let done = DispatchSemaphore(value: 0)
        Task.detached { _ = await burrow?.roomLeave(); done.signal() }
        linkPoller?.cancel(); linkPoller = nil
        bridge?.close(); bridge = nil; room = nil
        let deadline = Date().addingTimeInterval(1.5)
        while done.wait(timeout: .now()) == .timedOut && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
    }

    /// The bridge's environment plus the player's name and picture as the game's user profile (RoomProfile).
    func gameEnvironment(_ bridge: VlanBridge) -> [String: String] {
        var environment = bridge.environment
        if let friends = writeGameFriends() { environment["DM_ONLINE_FRIENDS"] = friends.path }
        #if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
        let key = me?.key.p2p ?? name
        let animal: String = {
            if case .animal(let animal)? = avatar { return animal }
            return AvatarAnimals.animal(forKey: key)
        }()
        // Two devices of one player in one room: each says which it is ("Livia (iPhone)"); friends never see a suffix otherwise.
        let mine = me?.key.p2p
        let twice = mine != nil && (room?.members.contains { $0.person == mine } ?? false)
        let device = twice ? devices.first(where: \.this)?.label : nil
        environment.merge(RoomProfile.environment(name: name, device: device, picture: picture(of: avatar), animal: animal,
                                                  color: me?.color ?? AvatarAnimals.color(forKey: key), ring: devices.first(where: \.this)?.color,
                                                  in: OnlineStores.appFolder())) { _, profile in profile }
        #endif
        return environment
    }

    func attach(_ opened: BurrowRoom, _ room: OnlineRoom) throws {
        bridge = try VlanBridge(room: opened, titleID: room.titleID, hosting: room.hosting)
        self.room = room
        openedRoom = opened
        members(of: opened)
        linkPoller?.cancel()
        linkPoller = Task { [weak self] in
            while !Task.isCancelled {
                self?.measureLinks(opened)
                try? await Task.sleep(nanoseconds: 3 * 1_000_000_000)
            }
        }
        if room.isPublic {
            // Its events come from the room itself; Burrow hands only the identity's own room to the app's events.
            publicEvents = Task { [weak self] in
                while let event = await opened.nextEvent() {
                    guard let self, self.openedRoom === opened else { return }
                    self.roomEvent(event)
                }
            }
        } else if room.hosting {
            defaults.set([room.titleID, room.code], forKey: Self.roomKey)
            defaults.set(Date().timeIntervalSince1970, forKey: Self.roomAliveKey)
            roomKeeper = Task { [weak self] in
                var minutes = 0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 60 * 1_000_000_000)
                    guard let self, let burrow = self.burrow, self.room?.hosting == true else { return }
                    // The room is alive: if the app ends without leaving (a crash, iOS stopping it), it is kept for roomKeepFor after this.
                    self.defaults.set(Date().timeIntervalSince1970, forKey: Self.roomAliveKey)
                    minutes += 1
                    if minutes % 30 == 0 { try? await burrow.node().publishRoom(topic: room.titleID, passphrase: room.code) }
                }
            }
        }
    }

    /// Every few seconds. The roster carries the host's measurement of each member's link, the same numbers on every device;
    /// until it arrives, this device's own measurement fills in (a host measures every guest, a guest its link to the host).
    private func measureLinks(_ opened: BurrowRoom) {
        guard var current = withMembers(of: opened) else { return }
        let measured = Dictionary(opened.paths().map { ($0.slot, RoomLink($0)) }) { a, _ in a }
        if current.hosting {
            for i in current.members.indices where current.members[i].link == nil {
                current.members[i].link = measured[current.members[i].slot]
            }
        } else if current.me?.link == nil {
            current.me?.link = measured[0]
        }
        if current != room { room = current }
    }

    private func members(of opened: BurrowRoom) {
        if let updated = withMembers(of: opened), updated != room {
            room = updated
            writeGameFriends()
        }
    }

    @discardableResult
    func writeGameFriends() -> URL? {
        let inRoom = Set(room?.everyone.map(\.person) ?? [])
        return GameFriends.write(list.friends, inRoom: inRoom, in: OnlineStores.appFolder())
    }

    private func withMembers(of opened: BurrowRoom) -> OnlineRoom? {
        guard var room else { return nil }
        let mine = opened.slot()
        let known = room.members + (room.me.map { [$0] } ?? [])
        let everyone = opened.members().map { member -> RoomMember in
            var row = RoomMember(person: member.person, name: member.name, host: member.host, connected: member.connected, slot: member.slot)
            row.link = member.link.map(RoomLink.init) ?? (member.host ? nil : known.first { $0.slot == member.slot }?.link)
            return row
        }
        let members = everyone.filter { $0.slot != mine }
        room.me = everyone.first { $0.slot == mine }
        room.members = members
        room.players = members.filter(\.connected).count
        return room
    }

    func roomEvent(_ event: BurrowRoomEvent) {
        guard let bridge else {
            OnlineLog.note("rooms", "room event with no room open: \(event)")
            return
        }
        switch event {
        case .joined(_, let name): bridge.say("\(name) joined")
        case .back(_, let name): bridge.say("\(name) is back")
        case .away(_, let name): bridge.say("\(name) dropped, keeping their place for a minute")
        case .left(_, let name): bridge.say("\(name) left")
        case .path(let slot, let relayed):
            let who = room?.members.first(where: { $0.slot == slot })?.name ?? "slot \(slot)"
            bridge.say("path to \(who): \(relayed ? "relayed" : "direct")")
        case .reconnecting(let reason): bridge.say("reconnecting: \(reason)")
        case .reconnected(let seconds): bridge.say(String(format: "reconnected after %.1f s", seconds))
        case .said(let slot, let name, let text, let sent):
            guard var current = room else { return }
            current.lines.append(RoomLine(id: (current.lines.last?.id ?? 0) + 1, slot: slot, name: name, text: text,
                                          sent: Date(timeIntervalSince1970: TimeInterval(sent))))
            if current.lines.count > Self.roomLinesKept { current.lines.removeFirst(current.lines.count - Self.roomLinesKept) }
            room = current
            return
        case .ended(let reason):
            bridge.say("the room ended: \(reason)")
            leaveRoom()
            notice = .roomClosed
            return
        }
        if let opened = openedRoom { members(of: opened) }
    }

    static let roomLinesKept = 200
    /// The longest line Burrow carries, in UTF-8 bytes.
    public static let roomLineLimit = 512

    /// Says a line in the room's chat; it shows when the host sends it back, in the same order for everyone.
    @discardableResult
    public func say(_ text: String) async -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= Self.roomLineLimit else {
            OnlineLog.note("rooms", "say: \(text.isEmpty ? "empty line" : "line over \(Self.roomLineLimit) bytes")")
            return false
        }
        guard room != nil, let opened = openedRoom else {
            OnlineLog.note("rooms", "say: no room open")
            return false
        }
        do {
            try await opened.say(text: text)
            return true
        } catch {
            chatError = Self.reason(error)
            OnlineLog.note("rooms", "say: \(Self.reason(error))")
            return false
        }
    }

    func roomOpenedAgain() async {
        guard room == nil, let burrow, let opened = await burrow.room() else { return }
        let alive = defaults.double(forKey: Self.roomAliveKey)
        guard let kept = defaults.stringArray(forKey: Self.roomKey), kept.count == 2,
              Date().timeIntervalSince1970 - alive < Self.roomKeepFor else {
            // No room kept, or the app ended over ten minutes ago: start without one.
            defaults.removeObject(forKey: Self.roomKey)
            _ = await burrow.roomLeave()
            return
        }
        do {
            try attach(opened, OnlineRoom(titleID: kept[0], code: kept[1], hosting: true, players: 0))
            try? await burrow.node().publishRoom(topic: kept[0], passphrase: kept[1])
            notice = .roomBack
        } catch {
            OnlineLog.note("rooms", "the room kept for \(kept[0]) could not come back: \(Self.reason(error))")
            _ = await burrow.roomLeave()
        }
    }
}

extension P2PFriends {
    public func player(person: String) -> OnlinePlayer? {
        if let known = (list.friends + list.requests + list.sent + blocked).first(where: { $0.key.p2p == person }) { return known }
        return me?.key.p2p == person ? me : nil
    }

    public func player(for member: RoomMember) -> OnlinePlayer {
        var player = self.player(person: member.person)
            ?? OnlinePlayer(key: .p2p(member.person), username: member.name, friendCode: (try? personFriendCode(id: member.person)) ?? "",
                            color: AvatarAnimals.color(forKey: member.person))
        player.presence = member.connected ? OnlinePresence(status: .online) : .offline
        return player
    }
}

/// A room someone the player knows has open for a game: a friend (from their presence) or another of the player's own devices.
public struct OpenRoomOffer: Equatable, Identifiable, Sendable {
    public var id: String { link }
    public let link: String
    /// The friend's name, or the device's label for one of the player's own devices.
    public let host: String
    public let ownDevice: Bool
    /// The version of the game the host plays, when its presence says.
    public let version: String

    public init(link: String, host: String, ownDevice: Bool, version: String = "") {
        self.link = link
        self.host = host
        self.ownDevice = ownDevice
        self.version = version
    }
}

extension P2PFriends {
    /// The rooms open for this game that the player can join with one tap, own devices first, not the room already joined.
    public func roomOffers(titleID: String) -> [OpenRoomOffer] {
        let id = titleID.uppercased()
        let friends = list.sortedFriends.compactMap { friend -> OpenRoomOffer? in
            guard let link = joinableRoom(of: friend),
                  OnlineTitles.playTogether(OnlineRoom.read(link)?.titleID ?? friend.presence.titleID, id) else { return nil }
            return OpenRoomOffer(link: link, host: friend.displayName, ownDevice: false, version: friend.presence.version)
        }
        return ownRoomOffers.filter { OnlineTitles.playTogether(OnlineRoom.read($0.link)?.titleID ?? "", id) && $0.link != room?.link } + friends
    }
}
