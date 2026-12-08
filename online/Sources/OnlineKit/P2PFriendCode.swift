import Foundation
import BurrowKit

/// A player found by their friend code: shown before the request goes out, so the player can see who it reaches.
public struct FoundPlayer: Equatable, Sendable {
    public var person: String
    public var name: String
    /// The animal they chose (lowercase Burrow id), for the picture beside the name.
    public var animal: String
    var invite: String
}

extension P2PFriends {
    /// Looks a friend code up ("XXXX-XXXX-XXXX-XXXX", case, spaces and dashes ignored). Nil when nobody has it, or when
    /// it is the player's own; `notice` then says which.
    public func findPlayer(code: String) async -> FoundPlayer? {
        await open()
        guard let burrow else { notice = .unreachable; return nil }
        var found: FoundPlayer?
        await work {
            let match = try await burrow.findByCode(code: code)
            found = FoundPlayer(person: match.person, name: match.name, animal: match.animal, invite: match.invite)
        }
        if found?.person == me?.key.p2p { notice = .ownInvite; return nil }
        return found
    }

    /// Sends a friend request to a player found by code.
    @discardableResult
    public func sendRequest(to player: FoundPlayer) async -> Bool {
        await sendRequest(invite: player.invite)
    }
}
