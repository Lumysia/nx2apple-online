import Foundation

/// What a game starts with, the same on the Mac launcher and the iPhone shell: the room's environment when a room is open
/// for this game (DM_NETWORK=vlan, the bridge's address and relay, the room server, the local play table), else only the
/// playing profile. `.roomLost` when a room was wanted for this game but could not be opened again; the caller decides
/// whether to play offline and then asks `offline`.
@MainActor
public enum OnlineLaunch {
    public enum Start: Equatable {
        case ready([String: String])
        case roomLost
    }

    /// True when `environment` can answer at once, without opening anything (no room wanted for this game, or the room
    /// already open). The Mac launcher starts such games synchronously.
    public static func immediate(titleID: String, p2p: P2PFriends = .shared) -> [String: String]? {
        if let room = p2p.roomEnvironment(titleID: titleID) { return profile(room) }
        if !p2p.wantsRoom(titleID: titleID) { return offline }
        return nil
    }

    /// The playing profile's part (OnlineProfiles), under the room's: in a room the player's name and picture stay the room's.
    static func profile(_ environment: [String: String]) -> [String: String] {
        OnlineProfiles.shared.launchEnvironment().merging(environment) { _, room in room }
    }

    public static func environment(titleID: String, p2p: P2PFriends = .shared) async -> Start {
        if let now = immediate(titleID: titleID, p2p: p2p) { return .ready(now) }
        switch await p2p.roomLaunch(titleID: titleID) {
        case .ready(let room): return .ready(profile(room))
        case .lost: return .roomLost
        case .none: return .ready(offline)
        }
    }

    /// The environment without a room: the playing profile only, so a game that asks for online gets none.
    public static var offline: [String: String] { profile([:]) }
}
