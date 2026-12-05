import Foundation

/// Tells the player's friends which game they are playing while it runs: Nextendo shows a presence for 90 seconds, so it is sent
/// again every minute, and set back to offline when the game ends. The player turns it off on the friends page.
@MainActor
public final class NextendoPresenceFeed: ObservableObject {
    /// Which games friends see when the player shares what they play.
    public enum Games: Sendable {
        /// Every game the launcher starts.
        case all
        /// The games with online play on.
        case online
    }

    /// The one setting of what is shared by default.
    public static let sharedGames: Games = .all

    public static let shared = NextendoPresenceFeed()
    static let sharesKey = "nextendo.sharePresence"

    /// Friends see what the player plays. On unless the player turned it off.
    @Published public var shares: Bool {
        didSet { defaults.set(shares, forKey: Self.sharesKey) }
    }

    private let session: NextendoSession
    private let defaults: UserDefaults
    private let games: Games
    private var feed: Task<Void, Never>?

    public init(session: NextendoSession = .shared, defaults: UserDefaults = .standard, games: Games = NextendoPresenceFeed.sharedGames) {
        self.session = session
        self.defaults = defaults
        self.games = games
        shares = defaults.object(forKey: Self.sharesKey) as? Bool ?? true
    }

    /// Shows `titleID` as played from when `running` first says the game runs (a start that fails shows nothing) until it says the
    /// game ended, checked every few seconds at first, then each time the presence is sent. The game started last replaces any other.
    public func playing(_ titleID: String, while running: @escaping @MainActor () -> Bool) {
        guard shares, session.signedIn, games == .all || session.games.isEnabled(titleID) else { return }
        feed?.cancel()
        let config = session.api.config
        feed = Task {
            guard await Self.wait(seconds: config.presenceStartWait, until: running) else { return }
            repeat {
                await send(NextendoPresence(status: .playing, titleID: NextendoGames.key(titleID)))
                try? await Task.sleep(nanoseconds: UInt64(config.presenceInterval * 1_000_000_000))
            } while !Task.isCancelled && shares && running()
            if !Task.isCancelled { await send(.offline) }
        }
    }

    /// True once `condition` holds, false when it did not within `seconds` or the task was cancelled.
    private static func wait(seconds: TimeInterval, until condition: @MainActor () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !Task.isCancelled {
            if condition() { return true }
            if Date() >= end { return false }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
        return false
    }

    private func send(_ presence: NextendoPresence) async {
        let api = session.api
        _ = try? await session.authorized { try await api.publish(presence, access: $0) }
    }
}
