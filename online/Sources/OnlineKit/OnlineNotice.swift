public enum OnlineNotice: Equatable, Sendable {
    case unreachable
    case notAnInvite
    case ownInvite
    /// No player has the friend code that was looked up.
    case codeNotFound
    /// What was typed cannot be a friend code (16 letters and digits).
    case notACode
    /// The friend code belongs to someone who already is a friend.
    case alreadyFriends
    case noRoom
    case roomClosed
    case needsPlayer
    case roomBack
    case friends(String)
}

public enum FriendAction: String, CaseIterable, Sendable {
    case accept, decline, remove, block, unblock
}
