import Foundation
import BurrowKit

/// How the search for public rooms goes: off, still searching, rooms found, or nothing found after `patience`.
public enum LobbySearch: Equatable, Sendable {
    case off
    case searching
    case found(Int)
    case nothingYet

    public static let patience: Duration = .seconds(20)

    static func of(watching: Bool, rooms: Int, waited: Bool) -> LobbySearch {
        guard watching else { return .off }
        if rooms > 0 { return .found(rooms) }
        return waited ? .nothingYet : .searching
    }
}

struct LobbyQuery: Equatable {
    var titleID: String
    var version: String
}

/// One topic's stream of listing changes.
struct LobbyFeed {
    let next: () async -> BurrowLobbyChange?
    let close: () -> Void
}

/// Where public rooms are looked up; nil when the network is not reachable.
@MainActor
protocol LobbyBoards {
    func watch(_ topics: [Data], on p2p: P2PFriends) async throws -> [LobbyFeed]?
}

struct BurrowLobbyBoards: LobbyBoards {
    func watch(_ topics: [Data], on p2p: P2PFriends) async throws -> [LobbyFeed]? {
        await p2p.open()
        guard let burrow = p2p.burrow else { return nil }
        return try topics.map { topic in
            let watch = try burrow.publicWatch(topic: topic)
            return LobbyFeed(next: { await watch.next() }, close: { watch.close() })
        }
    }
}
