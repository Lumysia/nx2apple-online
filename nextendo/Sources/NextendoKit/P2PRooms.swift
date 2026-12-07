import Foundation
import BurrowKit

public struct OnlineRoom: Equatable, Sendable {
    public var titleID: String
    public var code: String
    public var hosting: Bool
    public var players: Int
    public var members: [RoomMember] = []

    public init(titleID: String, code: String, hosting: Bool, players: Int, members: [RoomMember] = []) {
        self.titleID = titleID
        self.code = code
        self.hosting = hosting
        self.players = players
        self.members = members
    }

    public var link: String { "nx2a-online://room/\(titleID.uppercased())/\(code)" }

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

public struct RoomMember: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var host: Bool
    public var connected: Bool
    public var slot: UInt16

    public init(id: String, name: String, host: Bool, connected: Bool, slot: UInt16 = 0) {
        self.id = id
        self.slot = slot
        self.name = name
        self.host = host
        self.connected = connected
    }
}

extension P2PFriends {
    @discardableResult
    public func hostRoom(titleID: String, game: String = "") async -> Bool {
        leaveRoom()
        await open()
        if phase == .needsSetup { notice = .needsPlayer; return false }
        guard let burrow else { notice = .unreachable; return false }
        let titleID = titleID.uppercased()
        let code = OnlineRoom.makeCode()
        do {
            let opened = try await burrow.roomHost(name: name, secret: try await roomSecret(topic: titleID, passphrase: code))
            try await burrow.node().publishRoom(topic: titleID, passphrase: code)
            try attach(opened, OnlineRoom(titleID: titleID, code: code, hosting: true, players: 0))
            bridge?.say("opened the room \(code)")
            // The player's own devices always see the room (to offer Join); friends as the visibility setting says.
            let feed = NextendoPresenceFeed.shared
            await share(OnlinePresence(status: .playing, titleID: titleID, game: game),
                        friends: feed.visibility == .playing ? nil : feed.presence(titleID))
            return true
        } catch {
            notice = .unreachable
            return false
        }
    }

    @discardableResult
    public func joinRoom(_ text: String, titleID: String? = nil) async -> Bool {
        guard let read = OnlineRoom.read(text, titleID: titleID) else { notice = .noRoom; return false }
        leaveRoom()
        await open()
        if phase == .needsSetup {
            awaitingPlayer = OnlineRoom(titleID: read.titleID, code: read.code, hosting: false, players: 1).link
            notice = .needsPlayer
            NotificationCenter.default.post(name: OnlineLinks.showFriends, object: nil)
            return false
        }
        guard let burrow else { notice = .unreachable; return false }
        guard let host = await burrow.node().findRoom(topic: read.titleID, passphrase: read.code) else { notice = .noRoom; return false }
        do {
            let joined = try await burrow.roomJoin(host: host, name: name, secret: try await roomSecret(topic: read.titleID, passphrase: read.code))
            try attach(joined, OnlineRoom(titleID: read.titleID, code: read.code, hosting: false, players: 1))
            bridge?.say("joined the room \(read.code)")
            return true
        } catch {
            notice = .unreachable
            return false
        }
    }

    public func leaveRoom() {
        let hosted = room?.hosting == true
        roomKeeper?.cancel()
        roomKeeper = nil
        bridge?.close()
        bridge = nil
        room = nil
        defaults.removeObject(forKey: Self.roomKey)
        if let burrow { Task { _ = await burrow.roomLeave() } }
        if hosted, let lastShared { Task { await share(lastShared, friends: lastSharedWithFriends) } }
    }

    public enum RoomLaunch: Equatable {
        case none
        case ready([String: String])
        case lost
    }

    public func wantsRoom(titleID: String) -> Bool {
        let id = titleID.uppercased()
        if let room, room.titleID == id { return true }
        return defaults.stringArray(forKey: Self.roomKey)?.first == id
    }

    public func roomLaunch(titleID: String) async -> RoomLaunch {
        let id = titleID.uppercased()
        if let room, room.titleID == id {
            return bridge.map { .ready(gameEnvironment($0)) } ?? .lost
        }
        guard let kept = defaults.stringArray(forKey: Self.roomKey), kept.first == id else { return .none }
        await open()
        await roomOpenedAgain()
        if let room, room.titleID == id, let bridge { return .ready(gameEnvironment(bridge)) }
        defaults.removeObject(forKey: Self.roomKey)
        notice = .roomClosed
        return .lost
    }

    public func roomEnvironment(titleID: String) -> [String: String]? {
        guard let room, room.titleID == titleID.uppercased() else { return nil }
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
        defaults.removeObject(forKey: Self.roomKey)
        defaults.removeObject(forKey: Self.roomAliveKey)
        let burrow = self.burrow
        let done = DispatchSemaphore(value: 0)
        Task.detached { _ = await burrow?.roomLeave(); done.signal() }
        bridge?.close(); bridge = nil; room = nil
        let deadline = Date().addingTimeInterval(1.5)
        while done.wait(timeout: .now()) == .timedOut && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
    }

    /// The bridge's environment plus the player's name and picture as the game's user profile (RoomProfile).
    func gameEnvironment(_ bridge: VlanBridge) -> [String: String] {
        var environment = bridge.environment
        #if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
        let key = me?.key.p2p ?? name
        let animal: String = {
            if case .animal(let animal)? = avatar { return animal }
            return AvatarAnimals.animal(forKey: key)
        }()
        // Two devices of one player in one room: each says which it is ("Livia (iPhone)"); friends never see a suffix otherwise.
        let mine = me?.key.p2p
        let twice = mine != nil && (room?.members.contains { $0.id == mine } ?? false)
        let device = twice ? devices.first(where: \.this)?.label : nil
        environment.merge(RoomProfile.environment(name: name, device: device, picture: picture(of: avatar), animal: animal,
                                                  color: AvatarAnimals.color(forKey: key), in: NextendoStores.appFolder())) { _, profile in profile }
        #endif
        return environment
    }

    private func attach(_ opened: BurrowRoom, _ room: OnlineRoom) throws {
        bridge = try VlanBridge(room: opened)
        self.room = room
        members(of: opened)
        if room.hosting {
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

    private func members(of opened: BurrowRoom) {
        let mine = opened.slot()
        let members = opened.members().filter { $0.slot != mine }
            .map { RoomMember(id: $0.person, name: $0.name, host: $0.host, connected: $0.connected, slot: $0.slot) }
        room?.members = members
        room?.players = members.filter(\.connected).count
    }

    func roomEvent(_ event: BurrowRoomEvent) {
        guard let bridge else { return }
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
        case .ended(let reason):
            bridge.say("the room ended: \(reason)")
            leaveRoom()
            notice = .roomClosed
            return
        }
        Task { [weak self] in
            guard let self, let opened = await self.burrow?.room() else { return }
            self.members(of: opened)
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
            _ = await burrow.roomLeave()
        }
    }
}

extension P2PFriends {
    public func player(for member: RoomMember) -> OnlinePlayer {
        var player = list.friends.first { $0.key.p2p == member.id }
            ?? OnlinePlayer(key: .p2p(member.id), username: member.name, friendCode: (try? personFriendCode(id: member.id)) ?? "",
                            color: AvatarAnimals.color(forKey: member.id))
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

    public init(link: String, host: String, ownDevice: Bool) {
        self.link = link
        self.host = host
        self.ownDevice = ownDevice
    }
}

extension P2PFriends {
    /// The rooms open for this game that the player can join with one tap, own devices first, not the room already joined.
    public func roomOffers(titleID: String) -> [OpenRoomOffer] {
        let id = titleID.uppercased()
        let friends = list.sortedFriends.compactMap { friend -> OpenRoomOffer? in
            guard let link = friend.presence.room, friend.presence.titleID.uppercased() == id, link != room?.link else { return nil }
            return OpenRoomOffer(link: link, host: friend.name, ownDevice: false)
        }
        return ownRoomOffers.filter { OnlineRoom.read($0.link)?.titleID == id && $0.link != room?.link } + friends
    }
}
