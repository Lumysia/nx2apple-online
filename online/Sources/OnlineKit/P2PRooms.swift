import Foundation
import BurrowKit
import BurrowModel

public struct OnlineRoom: Equatable, Sendable {
    public var titleID: String
    public var code: String
    public var hosting: Bool
    public var players: Int
    public var members: [RoomMember] = []
    public var isPublic = false
    public var hostAwayUntil: Date?

    public static let hostAwayWindow: TimeInterval = 120

    public init(titleID: String, code: String, hosting: Bool, players: Int, members: [RoomMember] = []) {
        self.titleID = titleID
        self.code = code
        self.hosting = hosting
        self.players = players
        self.members = members
    }

    public var link: String { Self.linkPrefix + "\(titleID.uppercased())/\(code)" }

    static let linkPrefix = "nx2a-online://room/"

    static func isLink(_ text: String) -> Bool { text.lowercased().hasPrefix(linkPrefix) }

    static func same(_ a: String, _ b: String) -> Bool {
        guard let first = read(a), let second = read(b) else { return false }
        return first == second
    }
    public var me: RoomMember?
    public var lines: [RoomLine] = []

    public var everyone: [RoomMember] {
        (members + (me.map { [$0] } ?? [])).sorted { ($0.host ? 0 : 1, $0.slot) < ($1.host ? 0 : 1, $1.slot) }
    }

    public func isMe(_ member: RoomMember) -> Bool { me?.slot == member.slot }

    public static func read(_ text: String, titleID: String? = nil) -> (titleID: String, code: String)? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isLink(text) {
            let parts = text.dropFirst(linkPrefix.count).prefix { $0 != "?" }.split(separator: "/").map(String.init)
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
        let letters = code.precomposedStringWithCompatibilityMapping.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        guard letters.count == 12 else { return nil }
        return stride(from: 0, to: 12, by: 4).map { i in String(letters.dropFirst(i).prefix(4)) }.joined(separator: "-")
    }
}

extension OnlineRoom {
    func watchingHost(at now: Date) -> OnlineRoom {
        var room = self
        let away = !hosting && !members.contains { $0.host && $0.connected }
        room.hostAwayUntil = away ? (hostAwayUntil ?? now.addingTimeInterval(Self.hostAwayWindow)) : nil
        return room
    }

    func seated(_ everyone: [RoomMember], mine: UInt16) -> OnlineRoom {
        var room = self
        room.me = everyone.first { $0.slot == mine }
        room.members = everyone.filter { $0.slot != mine }
        room.players = room.members.filter(\.connected).count
        return room
    }
}

public struct RoomLink: Equatable, Sendable {
    public enum Quality: Sendable { case good, ok, poor }
    public var rttMs: Double
    public var direct: Bool
    public var relay: String?

    public init(rttMs: Double, direct: Bool, relay: String?) { self.rttMs = rttMs; self.direct = direct; self.relay = relay }

    init(_ path: BurrowPath) { self.init(rttMs: path.rttMs, direct: path.direct, relay: path.relay) }

    static let goodBelowMs = 60.0, okBelowMs = 120.0

    public var quality: Quality { rttMs < Self.goodBelowMs ? .good : rttMs < Self.okBelowMs ? .ok : .poor }
    public var milliseconds: Int { Int(rttMs.rounded()) }

    /// The relay's own region code when its host name starts with one (`use1-1.relay.example`), else nil.
    public var region: String? {
        guard !direct, let relay, let first = relay.split(separator: ".").first, first.contains("-"),
              let code = first.split(separator: "-").first, !code.isEmpty else { return nil }
        return String(code)
    }

    /// What the relay itself says it is: its region code, or its host name when it has none. No table of known relays.
    public var regionLabel: String? {
        guard !direct, let relay, !relay.isEmpty else { return nil }
        return region?.uppercased() ?? relay
    }
}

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
    public var id: UInt16 { slot }
    var networkAccountID: String { VlanBridge.networkAccountID(person: person, device: device) }
    public var person: String
    public var name: String
    public var host: Bool
    public var connected: Bool
    public var slot: UInt16
    public var device: String
    public var link: RoomLink?

    public init(person: String, name: String, host: Bool, connected: Bool, slot: UInt16 = 0, device: String = "") {
        self.person = person
        self.slot = slot
        self.device = device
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

    public func ownDevice(of member: RoomMember) -> OwnDevice? {
        devices.first { $0.device == member.device }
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

    public func joinableRoom(of player: Person) -> String? {
        guard let link = player.playing.room, !link.isEmpty, !inRoom(link: link) else { return nil }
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

    static func notice(_ error: Error, otherwise: Notice) -> Notice {
        let said = Notice.of(error)
        return [Notice.theyNeedUpdate, .weNeedUpdate].contains(said) ? said : otherwise
    }

    func roomFailed(_ notice: Notice, _ line: String) -> Bool {
        self.notice = notice
        OnlineLog.note("rooms", line)
        return false
    }

    @discardableResult
    public func reopenEndedRoom() async -> Bool {
        guard let titleID = endedRoomTitle else {
            OnlineLog.note("rooms", "reopen: no room ended here")
            return false
        }
        return await hostRoom(titleID: titleID)
    }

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
                return roomFailed(Self.notice(error, otherwise: .unreachable), "join \(read.titleID): \(Self.reason(error))")
            }
        }
    }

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
        if let link = room?.link { if hosted { endInvites(of: link) } else { forgetInvites(of: link) } }
        let opened = openedRoom, wasPublic = room?.isPublic == true
        openedRoom = nil
        publicEvents?.cancel()
        publicEvents = nil
        linkPoller?.cancel()
        linkPoller = nil
        roomKeeper?.cancel()
        roomKeeper = nil
        hostWatch?.cancel()
        hostWatch = nil
        rememberGameInbox()
        gameToRestartInRoom = nil
        bridge?.close()
        bridge = nil
        room = nil
        forgetKeptRoom()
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
        return keptRoom.map { OnlineTitles.playTogether($0.titleID, titleID) } ?? false
    }

    public func roomLaunch(titleID: String) async -> RoomLaunch {
        if let room, room.isFor(titleID) {
            guard let bridge = keepBridgeAlive() else {
                OnlineLog.note("rooms", "start \(titleID): in the room but its network bridge is gone")
                return .lost
            }
            return .ready(gameEnvironment(bridge))
        }
        guard let kept = keptRoom, OnlineTitles.playTogether(kept.titleID, titleID) else { return .none }
        await open()
        await resumeRoom()
        if let room, room.isFor(titleID), let bridge { return .ready(gameEnvironment(bridge)) }
        forgetKeptRoom()
        notice = .roomClosed
        OnlineLog.note("rooms", "start \(titleID): the room kept for this game did not open again")
        return .lost
    }

    public func roomEnvironment(titleID: String) -> [String: String]? {
        guard let room, room.isFor(titleID) else { return nil }
        return keepBridgeAlive().map(gameEnvironment)
    }

    @discardableResult
    func keepBridgeAlive() -> VlanBridge? {
        guard let bridge, let opened = openedRoom, let room else { return bridge }
        if bridge.answers { return bridge }
        OnlineLog.note("rooms", "the room's network bridge stopped answering (the system closed its sockets), opening it again")
        rememberGameInbox()
        bridge.close()
        do {
            self.bridge = try VlanBridge(room: opened, titleID: room.titleID, hosting: room.hosting)
            carryRunningGame()
        } catch {
            self.bridge = nil
            OnlineLog.note("rooms", "the room's network bridge could not open again: \(Self.reason(error))")
        }
        return self.bridge
    }

    private static let roomKey = "p2p.room"
    private static let roomAliveKey = "p2p.roomAlive"
    private static let hostRole = "host"
    private static let guestRole = "guest"
    static let roomKeepFor: TimeInterval = 10 * 60
    static let linkMeasureEvery: Duration = .seconds(3)
    static let roomAliveEvery: Duration = .seconds(15)
    static let roomRepublishEvery = 30

    public func leaveRoomForQuit() {
        guard room != nil else { return }
        if room?.isPublic == true {
            leaveRoom()
            return
        }
        forgetKeptRoom()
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

    func gameEnvironment(_ bridge: VlanBridge) -> [String: String] {
        var environment = bridge.environment.merging(identityEnvironment()) { _, identity in identity }
        let key = me?.id ?? name
        let animal: String = {
            if case .preset(let preset)? = avatar { return preset }
            return Look.animal(forKey: key)
        }()
        let mine = me?.id
        let twice = mine != nil && (room?.members.contains { $0.person == mine } ?? false)
        let device = twice ? devices.first(where: \.this)?.label : nil
        environment.merge(RoomProfile.environment(name: name, device: device, picture: picture(of: avatar), animal: animal,
                                                  color: me?.color ?? Look.color(forKey: key), ring: devices.first(where: \.this)?.color,
                                                  in: AppFolders.data())) { _, profile in profile }
        return environment
    }

    func attach(_ opened: BurrowRoom, _ room: OnlineRoom) throws {
        endedRoomTitle = nil
        bridge = try VlanBridge(room: opened, titleID: room.titleID, hosting: room.hosting)
        self.room = room
        openedRoom = opened
        members(of: opened)
        carryRunningGame()
        linkPoller?.cancel()
        linkPoller = Task { [weak self] in
            while !Task.isCancelled {
                self?.measureLinks(opened)
                try? await Task.sleep(for: Self.linkMeasureEvery)
            }
        }
        if room.isPublic {
            publicEvents = Task { [weak self] in
                while let event = await opened.nextEvent() {
                    guard let self, self.openedRoom === opened else { return }
                    self.roomEvent(event)
                }
            }
        } else {
            keep(room)
            roomKeeper = Task { [weak self] in
                var minutes = 0
                while !Task.isCancelled {
                    try? await Task.sleep(for: Self.roomAliveEvery)
                    guard let self, self.room?.link == room.link else { return }
                    self.keep(room)
                    minutes += 1
                    if room.hosting, minutes % Self.roomRepublishEvery == 0, let burrow = self.burrow {
                        try? await burrow.node().publishRoom(topic: room.titleID, passphrase: room.code)
                    }
                }
            }
        }
    }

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
        if let updated = withMembers(of: opened)?.watchingHost(at: Date()), updated != room {
            room = updated
            writeGameFriends()
        }
        watchHost()
    }

    func watchHost() {
        guard let until = room?.hostAwayUntil else {
            if hostWatch != nil { OnlineLog.note("rooms", "the host is back") }
            hostWatch?.cancel()
            hostWatch = nil
            return
        }
        guard hostWatch == nil else { return }
        OnlineLog.note("rooms", "the host is away, the room waits \(Int(until.timeIntervalSinceNow.rounded())) s for them")
        hostWatch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, until.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            self?.hostAwayEnded()
        }
    }

    func hostAwayEnded(at now: Date = Date()) {
        guard let room, let until = room.hostAwayUntil, until <= now else { return }
        OnlineLog.note("rooms", "the host did not come back within \(Int(OnlineRoom.hostAwayWindow)) s, the room for \(room.titleID) ended")
        endInvites(of: room.link)
        leaveRoom()
        endedRoomTitle = room.titleID
        notice = .roomClosed
    }

    func identityEnvironment() -> [String: String] {
        guard burrow != nil, let me else {
            OnlineLog.note("rooms", "a local-only player: the game gets no network service account and no friends")
            return [:]
        }
        let account = room?.me?.networkAccountID ?? VlanBridge.networkAccountID(person: me.id, device: devices.first(where: \.this)?.device)
        var environment = ["DM_NSA_ID": account]
        if let friends = writeGameFriends() { environment["DM_ONLINE_FRIENDS"] = friends.path }
        return environment
    }

    @discardableResult
    func writeGameFriends() -> URL? {
        GameFriends.write(list.friends, inRoom: room?.members ?? [], in: AppFolders.data())
    }

    private func withMembers(of opened: BurrowRoom) -> OnlineRoom? {
        guard let room else { return nil }
        let known = room.everyone
        let everyone = opened.members().map { member -> RoomMember in
            var row = RoomMember(person: member.person, name: member.name, host: member.host, connected: member.connected, slot: member.slot,
                                 device: member.device)
            row.link = member.link.map(RoomLink.init) ?? (member.host ? nil : known.first { $0.slot == member.slot }?.link)
            return row
        }
        return room.seated(everyone, mine: opened.slot())
    }

    func roomEvent(_ event: BurrowRoomEvent) {
        guard room != nil else {
            OnlineLog.note("rooms", "room event with no room open: \(event)")
            return
        }
        if bridge == nil { OnlineLog.note("rooms", "room event with no network bridge: \(event)") }
        switch event {
        case .joined(_, let name): bridge?.say("\(name) joined")
        case .back(_, let name): bridge?.say("\(name) is back")
        case .away(_, let name): bridge?.say("\(name) dropped, keeping their place for a minute")
        case .left(_, let name): bridge?.say("\(name) left")
        case .path(let slot, let relayed):
            let who = room?.members.first(where: { $0.slot == slot })?.name ?? "slot \(slot)"
            bridge?.say("path to \(who): \(relayed ? "relayed" : "direct")")
        case .reconnecting(let reason): bridge?.say("reconnecting: \(reason)")
        case .reconnected(let seconds): bridge?.say(String(format: "reconnected after %.1f s", seconds))
        case .said(let slot, let name, let text, let sent):
            guard var current = room else { return }
            current.lines.append(RoomLine(id: (current.lines.last?.id ?? 0) + 1, slot: slot, name: name, text: text,
                                          sent: Date(timeIntervalSince1970: TimeInterval(sent))))
            if current.lines.count > Self.roomLinesKept { current.lines.removeFirst(current.lines.count - Self.roomLinesKept) }
            room = current
            return
        case .ended(let reason):
            bridge?.say("the room ended: \(reason)")
            if let link = room?.link { endInvites(of: link) }
            leaveRoom()
            notice = .roomClosed
            return
        }
        if let opened = openedRoom { members(of: opened) }
    }

    static let roomLinesKept = 200
    public static let roomLineLimit = 512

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

    struct KeptRoom: Equatable {
        var titleID: String
        var code: String
        var hosting: Bool

        var link: String { OnlineRoom(titleID: titleID, code: code, hosting: hosting, players: 0).link }
    }

    var keptRoom: KeptRoom? {
        guard let kept = defaults.stringArray(forKey: Self.roomKey), kept.count >= 2 else { return nil }
        return KeptRoom(titleID: kept[0], code: kept[1], hosting: kept.count < 3 || kept[2] == Self.hostRole)
    }

    var keptRoomFresh: Bool {
        let keepFor = keptRoom?.hosting == true ? OnlineRoom.hostAwayWindow : Self.roomKeepFor
        return Date().timeIntervalSince1970 - defaults.double(forKey: Self.roomAliveKey) < keepFor
    }

    func keep(_ room: OnlineRoom, at time: Date = Date()) {
        defaults.set([room.titleID, room.code, room.hosting ? Self.hostRole : Self.guestRole], forKey: Self.roomKey)
        defaults.set(time.timeIntervalSince1970, forKey: Self.roomAliveKey)
    }

    func forgetKeptRoom() {
        defaults.removeObject(forKey: Self.roomKey)
        defaults.removeObject(forKey: Self.roomAliveKey)
    }

    func resumeRoom() async {
        guard room == nil else { return }
        let opened = await burrow?.room()
        guard room == nil else { return }
        guard let kept = keptRoom, keptRoomFresh else {
            if keptRoom != nil || opened != nil { OnlineLog.note("rooms", "the room kept from before is too old to come back to") }
            if let kept = keptRoom {
                endInvites(of: kept.link)
                if kept.hosting {
                    endedRoomTitle = kept.titleID
                    notice = .roomClosed
                }
            }
            forgetKeptRoom()
            if opened != nil, let burrow { _ = await burrow.roomLeave() }
            return
        }
        guard kept.hosting else {
            OnlineLog.note("rooms", "joining the room for \(kept.titleID) again")
            if !(await roomOpener.join(kept.link, on: self)) {
                OnlineLog.note("rooms", "the room for \(kept.titleID) did not take this device back")
                forgetKeptRoom()
            }
            return
        }
        guard let opened else {
            OnlineLog.note("rooms", "the room hosted for \(kept.titleID) comes back when its host side opens again")
            return
        }
        do {
            try attach(opened, OnlineRoom(titleID: kept.titleID, code: kept.code, hosting: true, players: 0))
            try? await burrow?.node().publishRoom(topic: kept.titleID, passphrase: kept.code)
            notice = .roomBack
        } catch {
            OnlineLog.note("rooms", "the room kept for \(kept.titleID) could not come back: \(Self.reason(error))")
            forgetKeptRoom()
            if let burrow { _ = await burrow.roomLeave() }
        }
    }
}

extension P2PFriends {
    public func person(for member: RoomMember) -> Person {
        var person = self.person(member.person) ?? stranger(member.person, name: member.name)
        person.presence = member.connected ? .online : .offline
        return person
    }
}

public struct OpenRoomOffer: Equatable, Identifiable, Sendable {
    public var id: String { link }
    public let link: String
    public let host: String
    public let ownDevice: Bool
    public let version: String
    public let compat: Compat?
    public let game: String

    public init(link: String, host: String, ownDevice: Bool, version: String = "", compat: Compat? = nil, game: String = "") {
        self.link = link
        self.host = host
        self.ownDevice = ownDevice
        self.version = version
        self.compat = compat
        self.game = game
    }

    public var joinable: Bool { compat != .theyNeedUpdate && compat != .weNeedUpdate }
}

extension P2PFriends {
    public func roomOffers(titleID: String) -> [OpenRoomOffer] {
        let id = titleID.uppercased()
        let friends = list.sortedFriends.compactMap { friend -> OpenRoomOffer? in
            guard let link = joinableRoom(of: friend),
                  OnlineTitles.playTogether(OnlineRoom.read(link)?.titleID ?? friend.playing.titleID, id) else { return nil }
            return OpenRoomOffer(link: link, host: friend.displayName, ownDevice: false, version: friend.playing.version, compat: friend.compat,
                                 game: OnlineLibrary.name(of: friend.playing))
        }
        return ownRoomOffers.filter { OnlineTitles.playTogether(OnlineRoom.read($0.link)?.titleID ?? "", id) && $0.link != room?.link } + friends
    }
}
