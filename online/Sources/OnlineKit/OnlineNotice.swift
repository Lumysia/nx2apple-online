public enum OnlineNotice: Equatable, Sendable {
    case unreachable
    case notAnInvite
    case ownInvite
    /// No player has the friend code that was looked up.
    case codeNotFound
    case noRoom
    case roomClosed
    case needsPlayer
    case roomBack
    case friends(String)
}

public enum FriendAction: String, CaseIterable, Sendable {
    case accept, decline, remove, block, unblock
}
