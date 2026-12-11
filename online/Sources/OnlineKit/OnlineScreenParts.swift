import Foundation
public enum FriendPageAction: CaseIterable, Sendable {
    case message
    case join
    case playTogether
}
public enum FriendManageAction: CaseIterable, Sendable {
    case favorite
    case mute
    case block
    case remove

    public var destructive: Bool { self == .block || self == .remove }
}
public enum MyProfilePart: CaseIterable, Sendable {
    case players
    case recoveryPhrase
    case player
    case blocked
    case thisDevice
    case onlineSettings
}
public enum OnlineSettingsPart: CaseIterable, Sendable {
    case chats
    case email
    case networkCheck
    case relays
    case boards
    case pkarr
}
