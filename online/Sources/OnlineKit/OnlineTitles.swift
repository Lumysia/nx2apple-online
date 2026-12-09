import Foundation

/// Which games play in the same rooms, from the games' own control data: each lists the local communication ids it can play
/// with (`LocalCommunicationId`, eight in `control.nacp`), and two titles that share one play together (Scarlet lists Violet).
/// The player's library gives the ids of its games; other players' presence gives the ids of theirs.
@MainActor
public enum OnlineTitles {
    static var learned: [String: Set<String>] = [:]

    public static func key(_ titleID: String) -> String { titleID.trimmingCharacters(in: .whitespaces).uppercased() }

    /// The local communication ids in a game's `control.nacp` (`0x30B0`, eight little-endian u64), without zeros.
    public nonisolated static func communicationIDs(nacp: Data) -> [String] {
        guard nacp.count >= 0x30F0 else { return [] }
        let bytes = [UInt8](nacp[nacp.startIndex + 0x30B0 ..< nacp.startIndex + 0x30F0])
        var ids: [String] = []
        for slot in 0..<8 {
            var value: UInt64 = 0
            for i in 0..<8 { value |= UInt64(bytes[slot * 8 + i]) << (i * 8) }
            let id = String(format: "%016llX", value)
            if value != 0, !ids.contains(id) { ids.append(id) }
        }
        return ids
    }

    /// What another player's game says it plays with (their presence), kept for matching their rooms.
    public static func learn(_ titleID: String, ids: [String]) {
        let id = key(titleID)
        guard !id.isEmpty, !ids.isEmpty else { return }
        learned[id] = Set(ids.map(key))
    }

    public static func ids(of titleID: String) -> Set<String> {
        let id = key(titleID)
        return Set(OnlineLibrary.game(id)?.communicationIDs ?? []).union(learned[id] ?? [])
    }

    public static func playTogether(_ a: String, _ b: String) -> Bool {
        let a = key(a), b = key(b)
        if a.isEmpty || b.isEmpty { return false }
        if a == b { return true }
        let idsA = ids(of: a), idsB = ids(of: b)
        return idsA.contains(b) || idsB.contains(a) || !idsA.isDisjoint(with: idsB)
    }
}

extension OnlineRoom {
    @MainActor public func isFor(_ titleID: String) -> Bool { OnlineTitles.playTogether(self.titleID, titleID) }
}
