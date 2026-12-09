import Foundation
import BurrowKit

public struct FoundPlayer: Equatable, Sendable {
    public var person: String
    public var name: String
    public var animal: String?
    public var color: String
    var invite: String
}

extension P2PFriends {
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

    nonisolated static func friendCode(_ typed: String) -> String? {
        let letters = typed.precomposedStringWithCompatibilityMapping.uppercased().compactMap { c -> Character? in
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

    @discardableResult
    public func sendRequest(to player: FoundPlayer) async -> Bool {
        await sendRequest(invite: player.invite)
    }
}
