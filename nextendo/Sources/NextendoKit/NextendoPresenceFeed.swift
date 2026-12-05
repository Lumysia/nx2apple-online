import Foundation

/// Tells the player's friends which game they are playing while it runs: Nextendo shows a presence for 90 seconds, so it is sent
/// again every minute, and set back to offline when the game ends. The player turns it off on the friends page.
@MainActor
public final class NextendoPresenceFeed: ObservableObject {
    public static let shared = NextendoPresenceFeed()
    static let sharesKey = "nextendo.sharePresence"

    /// Friends see what the player plays. On unless the player turned it off.
    @Published public var shares: Bool {
        didSet { defaults.set(shares, forKey: Self.sharesKey) }
    }

    private let session: NextendoSession
    private let defaults: UserDefaults
    private var feed: Task<Void, Never>?

    public init(session: NextendoSession = .shared, defaults: UserDefaults = .standard) {
        self.session = session
        self.defaults = defaults
        shares = defaults.object(forKey: Self.sharesKey) as? Bool ?? true
    }

    /// Shows `titleID` as played until `running` says the game ended (checked each minute). The game started last replaces any
    /// other. On iPhone and iPad the game runs in the app, so its presence ends with the app.
    public func playing(_ titleID: String, while running: @escaping @MainActor () -> Bool = { true }) {
        guard shares, session.signedIn else { return }
        feed?.cancel()
        let interval = session.api.config.presenceInterval
        feed = Task {
            repeat {
                await send(NextendoPresence(status: .playing, titleID: NextendoGames.key(titleID)))
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            } while !Task.isCancelled && shares && running()
            if !Task.isCancelled { await send(.offline) }
        }
    }

    private func send(_ presence: NextendoPresence) async {
        let api = session.api
        _ = try? await session.authorized { try await api.publish(presence, access: $0) }
    }
}
