import Foundation
import BurrowKit
import BurrowModel

public struct OnlinePresence: Equatable, Sendable {
    public var status: Person.Status
    public var titleID: String
    public var game: String
    public var version: String
    public var communicationIDs: [String]
    public var room: String?

    public init(status: Person.Status, titleID: String = "", game: String = "", version: String = "", communicationIDs: [String] = [],
                room: String? = nil) {
        self.status = status
        self.titleID = titleID
        self.game = game
        self.version = version
        self.communicationIDs = communicationIDs
        self.room = room
    }

    public init(_ presence: Presence) {
        switch presence {
        case .offline: self.init(status: .offline)
        case .online: self.init(status: .online)
        case .playing(let titleID, let sent, let room):
            let game = PresenceGame.decode(sent)
            self.init(status: .playing, titleID: String(format: "%016llX", titleID), game: game.name, version: game.version,
                      communicationIDs: game.ids, room: room)
        }
    }

    public var burrow: Presence {
        switch status {
        case .offline: .offline
        case .online: .online
        case .playing: .playing(titleId: UInt64(titleID, radix: 16) ?? 0, game: PresenceGame.encode(name: game, version: version, ids: communicationIDs),
                                room: room)
        }
    }

    @MainActor public static func playing(_ titleID: String, game: String = "") -> OnlinePresence {
        let known = OnlineLibrary.game(titleID)
        let name = game.isEmpty ? known?.name ?? "" : game
        return OnlinePresence(status: .playing, titleID: titleID.uppercased(), game: name, version: known?.version ?? "",
                              communicationIDs: known?.communicationIDs ?? [])
    }

    public static let offline = OnlinePresence(status: .offline)
}

extension Person {
    public var playing: OnlinePresence { OnlinePresence(presence) }
}
