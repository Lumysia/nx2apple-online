import Foundation
import BurrowModel

public enum AvatarAnimals {
    public static var names: [String] { Look.defaultAnimals.map(\.name) }

    public static let backgrounds: [String] = (0..<12).map { Look.pastel(hue: Double($0) / 12) } + ["#9AA3AD", "#5C6670"]

    public static let rings = ["#FF6B6B", "#4D96FF", "#FFD93D", "#6BCB77", "#B983FF", "#FF9F45", "#2EC4B6", "#F15BB5"]

    public static let look = Look(scheme: "nx2a-online",
                                  fields: Look.Fields(nickname: "nx2a.nickname", favorite: "nx2a.favorite", formerAnimal: "nx2a.animal", formerColor: "nx2a.color"),
                                  presets: Look.defaultAnimals,
                                  backgrounds: backgrounds, rings: rings, madeUpName: { madeUpName() })

    static func choseCatFace(_ animal: String?) -> Bool { animal?.caseInsensitiveCompare("Lynx") == .orderedSame }

    nonisolated(unsafe) public static var word: (String) -> String = { $0 }
    nonisolated(unsafe) public static var namePattern: () -> String = { "%1$@ %2$@" }

    public static func displayName(_ animal: String) -> String { word(animal) }

    public static func madeUpName() -> (name: String, preset: String) {
        madeUpName(adjective: adjectives.randomElement()!, animal: names.randomElement()!)
    }

    static func madeUpName(adjective: String, animal: String) -> (name: String, preset: String) {
        (String(format: namePattern(), word(adjective), word(animal)), animal)
    }

    private static let adjectives = ["Sunny", "Lucky", "Brave", "Cosy", "Swift", "Merry", "Clever", "Gentle", "Bouncy", "Sleepy", "Jolly", "Mighty"]
}

extension Person {
    public var avatarEmoji: String? { AvatarAnimals.look.emoji(of: self) }
}
