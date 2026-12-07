import Foundation

@MainActor
public enum OnlineLinks {
    public static var play: (@MainActor (String) -> Void)?
    /// Posted when the app should show the Friends page (the player setup), e.g. for a room link on a device with no player yet.
    public static let showFriends = Notification.Name("io.github.lumysia.nx2apple-online.openFriendsTab")
    /// Refreshes a built game (title ID) the way the library's Refresh button does.
    public static var refresh: (@MainActor (String) -> Void)?
    /// `nx2a-online://refresh/<title ID>` works only on a Mac that opted in, as it starts a build:
    /// `defaults write io.github.lumysia.nx2apple-online allowRefreshLinks -bool true`.
    public static let refreshLinksKey = "allowRefreshLinks"

    public static func join(_ link: String, friends: P2PFriends = .shared) async {
        guard await friends.joinRoom(link), let room = friends.room else { return }
        play?(room.titleID)
    }

    @discardableResult
    public static func open(_ url: URL, friends: P2PFriends = .shared) -> Bool {
        guard url.scheme?.lowercased() == "nx2a-online" else { return false }
        switch url.host?.lowercased() {
        case "room":
            Task { await join(url.absoluteString, friends: friends) }
        case "friend":
            Task { await friends.sendRequest(invite: url.absoluteString) }
        case "link":
            Task {
                await friends.open()
                guard friends.ready, friends.keeper else { return }
                await friends.addDevice(code: url.absoluteString)
            }
        case "refresh":
            let titleID = url.lastPathComponent.uppercased()
            guard UserDefaults.standard.bool(forKey: refreshLinksKey),
                  titleID.range(of: "^[0-9A-F]{16}$", options: .regularExpression) != nil else { return true }
            refresh?(titleID)
        default:
            return false
        }
        return true
    }
}
