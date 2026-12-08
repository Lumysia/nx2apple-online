import Foundation

@MainActor
public final class OnlinePresenceFeed: ObservableObject {
    public enum Visibility: String, CaseIterable, Sendable {
        case playing
        case online
        case offline
    }

    public static let shared = OnlinePresenceFeed()
    static let visibilityKey = "online.presence"
    static let earlierVisibilityKey = "nextendo.presence"

    @Published public var visibility: Visibility {
        didSet {
            defaults.set(visibility.rawValue, forKey: Self.visibilityKey)
            if let running = current { Task { await send(OnlinePresence(status: .playing, titleID: running), friends: presence(running)) } }
        }
    }

    private let p2p: P2PFriends
    private let defaults: UserDefaults
    private let startWait: TimeInterval
    /// How often a running game is shared again.
    private let interval: TimeInterval
    private var feed: Task<Void, Never>?
    private var current: String?

    public init(p2p: P2PFriends = .shared, defaults: UserDefaults = .standard, startWait: TimeInterval = 120, interval: TimeInterval = 60) {
        self.p2p = p2p
        self.defaults = defaults
        self.startWait = startWait
        self.interval = interval
        if defaults.object(forKey: Self.visibilityKey) == nil, let earlier = defaults.string(forKey: Self.earlierVisibilityKey) {
            defaults.set(earlier, forKey: Self.visibilityKey)
        }
        defaults.removeObject(forKey: Self.earlierVisibilityKey)
        visibility = defaults.string(forKey: Self.visibilityKey).flatMap(Visibility.init(rawValue:)) ?? .playing
    }

    public func playing(_ titleID: String, while running: @escaping @MainActor () -> Bool) {
        feed?.cancel()
        current = nil
        let key = titleID.trimmingCharacters(in: .whitespaces).uppercased()
        let startWait = startWait, interval = interval
        feed = Task {
            guard await Self.wait(seconds: startWait, until: running) else { return }
            current = key
            repeat {
                await send(OnlinePresence(status: .playing, titleID: key), friends: presence(key))
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            } while !Task.isCancelled && running()
            guard !Task.isCancelled else { return }
            current = nil
            // The game ended, the player did not leave: online again (offline only if they chose to appear so).
            await send(visibility == .offline ? .offline : OnlinePresence(status: .online))
        }
    }

    func presence(_ titleID: String) -> OnlinePresence {
        switch visibility {
        case .playing: return OnlinePresence(status: .playing, titleID: titleID)
        case .online: return OnlinePresence(status: .online)
        case .offline: return .offline
        }
    }

    private static func wait(seconds: TimeInterval, until condition: @MainActor () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !Task.isCancelled {
            if condition() { return true }
            if Date() >= end { return false }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
        return false
    }

    /// `presence` goes to the player's own devices, `friends` (the visibility setting's view, default the same) to friends.
    private func send(_ presence: OnlinePresence, friends: OnlinePresence? = nil) async {
        await p2p.share(presence, friends: friends)
    }
}
