import Foundation

/// What a chat (with a friend or a group) or a friend's page offers under Play together: an invite to the room the player is
/// in, or, out of rooms, a room to open for each game of the library, with the invite sent once it is open.
public enum PlayTogetherChoice: Equatable, Sendable {
    case invite(OnlineRoom)
    case host(OnlineGameInfo)
}

extension P2PFriends {
    public var playTogetherChoices: [PlayTogetherChoice] {
        if let room = invitableRoom { return [.invite(room)] }
        guard room == nil else { return [] }
        return OnlineLibrary.all().map { .host($0) }
    }

    /// Invites the conversation to the room, opening it first for a game; a room opened here starts its game.
    @discardableResult
    public func playTogether(_ choice: PlayTogetherChoice, in conversation: String) async -> Bool {
        switch choice {
        case .invite:
            return await sendInvite(to: conversation)
        case .host(let game):
            var opened: OnlineRoom?
            guard await openRoom(RoomOpening(titleID: game.titleID, game: game.name), play: { opened = $0 }), let opened else { return false }
            let sent = await sendInvite(to: conversation)
            OnlineLinks.playRoom(opened)
            return sent
        }
    }
}
