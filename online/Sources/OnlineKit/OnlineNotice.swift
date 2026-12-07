public enum OnlineNotice: Equatable, Sendable {
    case unreachable
    case notAnInvite
    case ownInvite
    case noRoom
    case roomClosed
    case needsPlayer
    case roomBack
    case friends(String)
}

public enum FriendAction: String, CaseIterable, Sendable {
    case accept, decline, remove, block, unblock
}
