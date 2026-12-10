import Foundation

@MainActor
public enum OnlineLaunch {
    public enum Start: Equatable {
        case ready([String: String])
        case roomLost
    }

    public static func immediate(titleID: String, p2p: P2PFriends = .shared) -> [String: String]? {
        if let room = p2p.roomEnvironment(titleID: titleID) { return profile(room) }
        if !p2p.wantsRoom(titleID: titleID) { return offline(p2p: p2p) }
        return nil
    }

    static func profile(_ environment: [String: String]) -> [String: String] {
        OnlineProfiles.shared.launchEnvironment().merging(environment) { _, room in room }
    }

    public static func environment(titleID: String, p2p: P2PFriends = .shared) async -> Start {
        if let now = immediate(titleID: titleID, p2p: p2p) { return .ready(now) }
        switch await p2p.roomLaunch(titleID: titleID) {
        case .ready(let room): return .ready(profile(room))
        case .lost: return .roomLost
        case .none: return .ready(offline(p2p: p2p))
        }
    }

    public static func offline(p2p: P2PFriends = .shared) -> [String: String] {
        var environment = profile([:])
        if let friends = p2p.offlineGameFriends() { environment["DM_ONLINE_FRIENDS"] = friends.path }
        return environment
    }
}
