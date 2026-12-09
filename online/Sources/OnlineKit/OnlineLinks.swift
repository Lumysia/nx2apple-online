import Foundation

@MainActor
public enum OnlineLinks {
    public static var play: (@MainActor (String) -> Void)?
    /// Posted when the app should show the Friends page (the player setup), e.g. for a room link on a device with no player yet.
    public nonisolated static let showFriends = Notification.Name("io.github.lumysia.nx2apple-online.openFriendsTab")
    /// Refreshes a built game (title ID) the way the library's Refresh button does. A link that arrives before the launcher
    /// set this (the link started the app) waits in `pendingRefresh` and runs as soon as it is set.
    public static var refresh: (@MainActor (String) -> Void)? {
        didSet {
            guard let refresh, !pendingRefresh.isEmpty else { return }
            let waiting = pendingRefresh
            pendingRefresh = []
            for titleID in waiting { note("refresh link: \(titleID) answered now that the launcher is up"); refresh(titleID) }
        }
    }
    static var pendingRefresh: [String] = []

    /// One line per link and per reason a link did nothing, in the unified log (subsystem NX2Apple, category links):
    /// `log show --last 10m --predicate 'subsystem == "NX2Apple" AND category == "links"'`.
    public static func note(_ line: String) { OnlineLog.note("links", line) }
    /// `nx2a-online://refresh/<title ID>` works only on a Mac that opted in, as it starts a build:
    /// `defaults write io.github.lumysia.nx2apple-online allowRefreshLinks -bool true`.
    public static let refreshLinksKey = "allowRefreshLinks"

    public static func join(_ link: String, friends: P2PFriends = .shared) async {
        guard await friends.joinRoom(link), let room = friends.room else {
            note("room link: not joined (\(friends.notice.map { "\($0)" } ?? "no notice"))")
            return
        }
        guard let play else {
            note("room link: joined \(room.titleID), no launcher to start the game yet")
            return
        }
        play(OnlineLibrary.owned(for: room.titleID)?.titleID ?? room.titleID)
    }

    @discardableResult
    public static func open(_ url: URL, friends: P2PFriends = .shared) -> Bool {
        guard url.scheme?.lowercased() == "nx2a-online" else { return false }
        note("link received: \(url.host ?? "")\(url.path)")
        switch url.host?.lowercased() {
        case "room":
            Task { await join(url.absoluteString, friends: friends) }
        case "friend":
            Task { await friends.sendRequest(invite: url.absoluteString) }
        case "link":
            Task {
                await friends.open()
                guard friends.ready, friends.keeper else {
                    note("device link: ignored, \(friends.ready ? "this device is not a keeper" : "no online player is open")")
                    return
                }
                await friends.addDevice(code: url.absoluteString)
            }
        case "refresh":
            let titleID = url.lastPathComponent.uppercased()
            guard UserDefaults.standard.bool(forKey: refreshLinksKey) else {
                note("refresh link: ignored, this Mac has not opted in (\(refreshLinksKey))"); return true
            }
            guard titleID.range(of: "^[0-9A-F]{16}$", options: .regularExpression) != nil else {
                note("refresh link: ignored, \(titleID) is not a title ID"); return true
            }
            if let refresh { refresh(titleID) } else {
                note("refresh link: \(titleID) waits for the launcher to open")
                pendingRefresh.append(titleID)
            }
        default:
            note("link ignored: nothing handles \(url.host ?? "an empty link")")
            return false
        }
        return true
    }
}
