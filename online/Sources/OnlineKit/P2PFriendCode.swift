import Foundation
import BurrowKit

/// A player found by their friend code: shown before the request goes out, so the player can see who it reaches.
public struct FoundPlayer: Equatable, Sendable {
    public var person: String
    public var name: String
    /// The animal they chose (the "nx2a.animal" field, as the picker names it); nil when they show a picture or set none.
    public var animal: String?
    /// The background behind their avatar: the one they chose, else the one derived from them.
    public var color: String
    var invite: String
}

extension P2PFriends {
    /// Looks a friend code up, as typed ("xxxx xxxx...", any case, with or without dashes). Nil, with `notice` saying why,
    /// when it cannot be a code (.notACode), nobody has it (.codeNotFound), it is the player's own (.ownInvite), they are
    /// already friends (.alreadyFriends), or nobody could be asked (.unreachable).
    public func findPlayer(code: String) async -> FoundPlayer? {
        guard let code = Self.friendCode(code) else { notice = .notACode; return nil }
        if code == me?.friendCode { notice = .ownInvite; return nil }
        await open()
        guard let burrow else { notice = .unreachable; return nil }
        do {
            let match = try await burrow.findByCode(code: code)
            if match.person == me?.key.p2p { notice = .ownInvite; return nil }
            if list.friends.contains(where: { $0.key.p2p == match.person }) { notice = .alreadyFriends; return nil }
            notice = nil
            return FoundPlayer(person: match.person, name: match.name, animal: match.fields[OnlineAvatar.animalField],
                               color: AvatarAnimals.background(match.fields[Self.colorField]) ?? AvatarAnimals.color(forKey: match.person),
                               invite: match.invite)
        } catch {
            notice = Self.isNetwork(error) ? .unreachable : .codeNotFound
            return nil
        }
    }

    /// A typed friend code in its written form "XXXX-XXXX-XXXX-XXXX" (Crockford base32: I and L read as 1, O as 0), or nil
    /// when it cannot be one.
    nonisolated static func friendCode(_ typed: String) -> String? {
        let letters = typed.uppercased().compactMap { c -> Character? in
            switch c {
            case "I", "L": return "1"
            case "O": return "0"
            case "-", " ", "\u{2010}", "\u{2011}", "\u{2013}", "\u{2014}": return nil
            default: return c
            }
        }
        let alphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        guard letters.count == 16, letters.allSatisfy(alphabet.contains) else { return nil }
        let text = String(letters)
        return stride(from: 0, to: 16, by: 4).map { i in
            String(text[text.index(text.startIndex, offsetBy: i)..<text.index(text.startIndex, offsetBy: i + 4)])
        }.joined(separator: "-")
    }

    /// Sends a friend request to a player found by code.
    @discardableResult
    public func sendRequest(to player: FoundPlayer) async -> Bool {
        await sendRequest(invite: player.invite)
    }
}
