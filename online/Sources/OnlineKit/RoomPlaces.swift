import Foundation

public enum RoomPlaces {
    public static let range = 2...32
    public static let usual = 4

    public static func clamped(_ value: Int) -> Int { min(max(value, range.lowerBound), range.upperBound) }

    public static func typed(_ text: String, current: Int) -> Int {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Int(text) { return clamped(value) }
        if !text.isEmpty, text.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }) { return range.upperBound }
        return clamped(current)
    }
}
