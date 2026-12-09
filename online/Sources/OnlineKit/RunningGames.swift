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

/// The network a running game plays on: none, as a console without one, or the open room's.
public enum GameNetwork: Equatable, Sendable {
    case offline
    case room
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
                gameInbox = 0
            case .keepPlayingOffline:
                OnlineLog.note("rooms", "leaving the room, \(title) plays on offline")
                setGameNetwork(.offline)
            }
        }
        leaveRoom()
    }

    /// Moves the open room's running game onto the room's network or off any network, without restarting it.
    /// Only a game started in a room can be moved: one started offline has no inbox to tell, and needs a restart to play in a room.
    @discardableResult
    public func setGameNetwork(_ network: GameNetwork) -> Bool {
        guard let title = gameInRoom else {
            OnlineLog.note("rooms", "game network: no game of this room runs")
            return false
        }
        rememberGameInbox()
        guard gameInbox != 0 else {
            OnlineLog.note("rooms", "game network: \(title) was started without a room, it needs a restart to play in one")
            return false
        }
        guard let bridge else {
            OnlineLog.note("rooms", "game network: the room has no network bridge for \(title)")
            return false
        }
        bridge.setGameNetwork(network, inbox: gameInbox)
        OnlineLog.note("rooms", network == .room ? "told \(title) to play on the room's network, without restarting" : "told \(title) to play on with no network")
        return true
    }

    /// The running game's inbox outlives the bridge that heard it, so a game left playing offline can join the next room.
    func rememberGameInbox() {
        if let port = bridge?.gameInbox, port != 0 { gameInbox = port }
    }

    /// A new bridge for a room whose game already runs takes the game over: joining while it runs, or a bridge opened again.
    /// A game that cannot be moved (started offline) or does not answer is offered a restart in the room, once per room.
    func carryRunningGame() {
        guard let title = gameInRoom, let link = room?.link else { return }
        guard setGameNetwork(.room), let bridge else { return askRestart(title, in: link) }
        let patience = gameMovePatience
        Task { [weak self] in
            try? await Task.sleep(for: patience)
            guard let self, self.bridge === bridge, !bridge.gameAnswered else { return }
            OnlineLog.note("rooms", "game network: \(title) did not answer on the room's network")
            self.gameInbox = 0
            self.askRestart(title, in: link)
        }
    }

    private func askRestart(_ title: String, in link: String) {
        guard restartDeclinedFor != link else { return }
        OnlineLog.note("rooms", "game network: asking to restart \(title) in the room")
        gameToRestartInRoom = title
    }

    /// The player chose Restart: the game quits the way its own quit ends it, then starts again in the room once it has ended.
    public func restartGameInRoom() {
        guard let title = gameToRestartInRoom else { return }
        gameToRestartInRoom = nil
        OnlineLog.note("rooms", "restarting \(title) in the room")
        RunningGames.quit(title)
        Task { [weak self] in
            for _ in 0..<Self.restartWaitSteps where RunningGames.titles().contains(title) {
                try? await Task.sleep(for: Self.restartWaitStep)
            }
            guard let self else { return }
            guard !RunningGames.titles().contains(title) else {
                return OnlineLog.note("rooms", "restart: \(title) is still running, not starting it again")
            }
            guard let room = self.room, room.isFor(title) else {
                return OnlineLog.note("rooms", "restart: the room for \(title) closed before it ended")
            }
            OnlineLinks.playRoom(room)
        }
    }

    /// The player chose Later: the game plays on as it is, and this room does not ask again.
    public func restartLater() {
        guard gameToRestartInRoom != nil else { return }
        gameToRestartInRoom = nil
        restartDeclinedFor = room?.link
    }

    static let restartWaitStep: Duration = .milliseconds(250)
    static let restartWaitSteps = 240
}
