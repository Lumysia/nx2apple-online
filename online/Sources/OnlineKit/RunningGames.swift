import Foundation

/// The games running on this device, as each app knows them: their title ids, and how to quit one the way the player would.
@MainActor
public enum RunningGames {
    public static var titles: () -> [String] = { [] }
    public static var quit: (String) -> Void = { _ in }
}

/// What happens to the room's game when the player leaves or closes the room while it runs.
public enum GameAfterRoom: Equatable, Sendable {
    /// The game ends the way its own quit ends it.
    case quit
    /// The game goes on, told the network is gone, as if started with Play offline.
    case keepPlayingOffline
}

extension P2PFriends {
    /// The running game of the open room, if any: leaving then asks what happens to it (`leaveRoom(_:)`).
    public var gameInRoom: String? {
        guard let room else { return nil }
        return RunningGames.titles().first { room.isFor($0) }
    }

    /// Leaves or closes the room; its running game quits or plays on offline, never silently.
    public func leaveRoom(_ game: GameAfterRoom) {
        if let title = gameInRoom {
            switch game {
            case .quit:
                OnlineLog.note("rooms", "leaving the room and quitting \(title)")
                RunningGames.quit(title)
            case .keepPlayingOffline:
                OnlineLog.note("rooms", "leaving the room, \(title) plays on offline")
                bridge?.goOffline()
            }
        }
        leaveRoom()
    }
}
