import Foundation
import BurrowKit
import BurrowModel

public struct RoomInvite: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case open(players: Int)
        case joined
        case ended
        case update(Compat)
    }

    public var titleID: String
    public var code: String
    public var game: OnlinePresence
    public var host: String
    public var hostName: String
    public var players: Int
    public var ended: Bool

    public init(titleID: String, code: String, game: OnlinePresence, host: String, hostName: String, players: Int, ended: Bool = false) {
        self.titleID = titleID
        self.code = code
        self.game = game
        self.host = host
        self.hostName = hostName
        self.players = players
        self.ended = ended
    }

    public var link: String { OnlineRoom(titleID: titleID, code: code, hosting: false, players: 0).link }

    public static func read(_ text: String) -> RoomInvite? {
        guard let token = text.split(whereSeparator: \.isWhitespace).map(String.init).first(where: { OnlineRoom.read($0) != nil && OnlineRoom.isLink($0) }),
              let room = OnlineRoom.read(token) else { return nil }
        let fields = Dictionary(token.split(separator: "?", maxSplits: 1).dropFirst().first.map(query) ?? [], uniquingKeysWith: { first, _ in first })
        let sent = PresenceGame.decode(fields["game"] ?? "")
        return RoomInvite(titleID: room.titleID, code: room.code,
                          game: OnlinePresence(status: .active, titleID: room.titleID, game: sent.name, version: sent.version, communicationIDs: sent.ids),
                          host: fields["host"] ?? "", hostName: fields["name"] ?? "", players: Int(fields["players"] ?? "") ?? 0, ended: fields["ended"] == "1")
    }

    public var text: String {
        var fields = [("game", PresenceGame.encode(name: game.game, version: game.version, ids: game.communicationIDs)), ("host", host), ("name", hostName),
                      ("players", String(players))]
        if ended { fields.append(("ended", "1")) }
        return link + "?" + fields.map { $0.0 + "=" + Self.escaped($0.1) }.joined(separator: "&")
    }

    private static let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    private static func escaped(_ value: String) -> String { value.addingPercentEncoding(withAllowedCharacters: plain) ?? "" }

    private static func query(_ text: Substring) -> [(String, String)] {
        text.split(separator: "&").compactMap { pair in
            let parts = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2, let value = parts[1].removingPercentEncoding else { return nil }
            return (parts[0], value)
        }
    }
}

extension P2PFriends {
    public func state(of invite: RoomInvite) -> RoomInvite.State {
        if inRoom(link: invite.link) { return .joined }
        if invite.ended { return .ended }
        if let compat = person(invite.host)?.compat, compat != .compatible { return .update(compat) }
        if advertises(invite.link, host: invite.host) { return .open(players: invite.players) }
        return .ended
    }

    /// A room is live only while its host offers that very room in their presence (gone when they go offline): the invite's
    /// message alone does not keep it alive, a host whose app ended never edits it to ended.
    func advertises(_ link: String, host: String) -> Bool {
        let hosts = list.friends.filter { host.isEmpty || $0.id == host }
        let rooms = hosts.compactMap(\.playing.room) + ownRoomOffers.map(\.link)
        return rooms.contains { OnlineRoom.same($0, link) }
    }

    @discardableResult
    public func sendInvite(to conversation: String) async -> Bool {
        guard let room = invitableRoom, let invite = invite(to: room) else {
            log("rooms", "invite to \(conversation): no room to invite to")
            return false
        }
        guard let message = await send(invite.text, to: conversation) else { return false }
        sentInvites.append(SentInvite(conversation: conversation, id: message.id, text: invite.text))
        return true
    }

    func invite(to room: OnlineRoom) -> RoomInvite? {
        let host: (id: String, name: String)? = room.hosting ? me.map { ($0.id, $0.name) } : room.everyone.first(where: \.host).map { ($0.person, $0.name) }
        guard let host else { return nil }
        return RoomInvite(titleID: room.titleID, code: room.code, game: .playing(room.titleID), host: host.id, hostName: host.name,
                          players: room.everyone.filter(\.connected).count)
    }

    func updateInvites(for room: OnlineRoom) {
        reviseInvites(of: room.link) { $0.players = room.everyone.filter(\.connected).count }
    }

    func endInvites(of link: String) {
        reviseInvites(of: link) { $0.ended = true }
        forgetInvites(of: link)
    }

    func forgetInvites(of link: String) {
        sentInvites.removeAll { invite in RoomInvite.read(invite.text).map { OnlineRoom.same($0.link, link) } ?? true }
    }

    static let invitesKey = "p2p.invites"

    var sentInvites: [SentInvite] {
        get { defaults.data(forKey: Self.invitesKey).flatMap { try? JSONDecoder().decode([SentInvite].self, from: $0) } ?? [] }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.invitesKey) }
    }

    private func reviseInvites(of link: String, _ change: (inout RoomInvite) -> Void) {
        for (index, sent) in sentInvites.enumerated() {
            guard var invite = RoomInvite.read(sent.text), OnlineRoom.same(invite.link, link) else { continue }
            change(&invite)
            guard invite.text != sent.text else { continue }
            sentInvites[index].text = invite.text
            Task { await edit(id: sent.id, to: invite.text, in: sent.conversation) }
        }
    }
}

struct SentInvite: Codable, Equatable {
    var conversation: String
    var id: String
    var text: String
}
