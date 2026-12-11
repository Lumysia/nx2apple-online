import Foundation

/// The actions on a friend's page, in the order both apps show them.
public enum FriendPageAction: CaseIterable, Sendable {
    case message
    case join
    case playTogether
}

/// The managing actions on a friend's page, in order; the destructive ones come last.
public enum FriendManageAction: CaseIterable, Sendable {
    case favorite
    case mute
    case block
    case remove

    public var destructive: Bool { self == .block || self == .remove }
}

/// The sections of My profile, in order.
public enum MyProfilePart: CaseIterable, Sendable {
    case players
    case recoveryPhrase
    case player
    case blocked
    case thisDevice
    case onlineSettings
}

/// The sections of the online settings, in order.
public enum OnlineSettingsPart: CaseIterable, Sendable {
    case chats
    case email
    case networkCheck
    case relays
    case boards
    case pkarr
}
