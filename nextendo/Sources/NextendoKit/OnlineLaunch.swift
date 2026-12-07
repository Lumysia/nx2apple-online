import Foundation

/// What a game starts with, the same on the Mac launcher and the iPhone shell: the room's environment when a room is open
/// for this game (DM_NETWORK=vlan, the bridge's address and relay, the local play table), else Nextendo's when the game is
/// enabled there, else nothing. `.roomLost` when a room was wanted for this game but could not be opened again; the caller
/// decides whether to play offline and then asks `offline`.
@MainActor
public enum OnlineLaunch {
    public enum Start: Equatable {
        case ready([String: String])
        case roomLost
    }

    /// True when `environment` can answer at once, without opening anything (no room wanted and Nextendo off for this game,
    /// or the room already open). The Mac launcher starts such games synchronously.
    public static func immediate(titleID: String, session: NextendoSession = .shared, p2p: P2PFriends = .shared) -> [String: String]? {
        if let room = p2p.roomEnvironment(titleID: titleID) { return profile(room) }
        if !p2p.wantsRoom(titleID: titleID) && !session.games.isEnabled(titleID) { return profile([:]) }
        return nil
    }

    /// The playing profile's part (OnlineProfiles), under the room's: in a room the player's name and picture stay the room's.
    static func profile(_ environment: [String: String]) -> [String: String] {
        OnlineProfiles.shared.launchEnvironment().merging(environment) { _, room in room }
    }

    public static func environment(titleID: String, session: NextendoSession = .shared, p2p: P2PFriends = .shared) async -> Start {
        if let now = immediate(titleID: titleID, session: session, p2p: p2p) { return .ready(now) }
        switch await p2p.roomLaunch(titleID: titleID) {
        case .ready(let room): return .ready(profile(room))
        case .lost: return .roomLost
        case .none: return .ready(await offline(titleID: titleID, session: session))
        }
    }

    /// The environment without a room: Nextendo's for a game enabled there, else nothing.
    public static func offline(titleID: String, session: NextendoSession = .shared) async -> [String: String] {
        profile(session.games.isEnabled(titleID) ? await session.launchEnvironment(titleID: titleID) : [:])
    }
}
