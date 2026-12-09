import Foundation

/// Games that are one game online: the two versions of a pair play in the same rooms (Scarlet with Violet), so a room for
/// one is a room for the other.
public enum OnlineTitles {
    static let pairs: [[String]] = [
        ["0100A3D008C5C000", "01008F6008C5E000"],
        ["0100ABF008968000", "01008DB008C2C000"],
        ["0100000011D90000", "010018E011D92000"],
        ["010003F003A34000", "0100187003A36000"],
    ]

    public static func key(_ titleID: String) -> String { titleID.trimmingCharacters(in: .whitespaces).uppercased() }

    public static func playTogether(_ a: String, _ b: String) -> Bool {
        let a = key(a), b = key(b)
        if a.isEmpty || b.isEmpty { return false }
        return a == b || pairs.contains { $0.contains(a) && $0.contains(b) }
    }
}

extension OnlineRoom {
    /// This room is for that game: the same title, or its pair.
    public func isFor(_ titleID: String) -> Bool { OnlineTitles.playTogether(self.titleID, titleID) }
}
