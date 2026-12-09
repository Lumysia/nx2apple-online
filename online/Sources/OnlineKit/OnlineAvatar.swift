import Foundation
import BurrowKit

public enum OnlineAvatar: Equatable, Hashable, Sendable {
    case animal(String)
    case picture(String)

    public static let animalField = "nx2a.animal"

    init?(_ profile: Profile) {
        if let hash = profile.picture {
            self = .picture(hash.hex)
        } else if let animal = profile.fields[Self.animalField], !animal.isEmpty {
            self = .animal(animal)
        } else {
            return nil
        }
    }
}

public enum AvatarAnimals {
    public static let all: [(name: String, emoji: String)] = [
        ("Otter", "🦦"), ("Panda", "🐼"), ("Fox", "🦊"), ("Koala", "🐨"), ("Penguin", "🐧"), ("Owl", "🦉"),
        ("Rabbit", "🐰"), ("Turtle", "🐢"), ("Squid", "🦑"), ("Hedgehog", "🦔"), ("Dolphin", "🐬"), ("Cat", "🐱"),
    ]

    static let known: [(name: String, emoji: String)] = [
        ("Lynx", "🐆"), ("Dog", "🐶"), ("Bear", "🐻"), ("Frog", "🐸"), ("Tiger", "🐯"), ("Lion", "🦁"), ("Monkey", "🐵"),
        ("Mouse", "🐭"), ("Hamster", "🐹"), ("Chick", "🐥"), ("Unicorn", "🦄"), ("Whale", "🐳"), ("Octopus", "🐙"),
        ("Duck", "🦆"), ("Sloth", "🦥"), ("Raccoon", "🦝"), ("Cow", "🐮"), ("Pig", "🐷"), ("Wolf", "🐺"), ("Bee", "🐝"),
    ]

    public static var names: [String] { all.map(\.name) }

    public static func emoji(_ name: String) -> String? {
        (all + known).first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.emoji
    }

    static func choseCatFace(_ animal: String?) -> Bool { animal?.caseInsensitiveCompare("Lynx") == .orderedSame }

    public static func animal(forKey id: String) -> String { all[Int(seed(id) % UInt64(all.count))].name }

    public static let backgrounds: [String] = (0..<12).map { step in
        let (r, g, b) = rgb(hue: Double(step) / 12, saturation: 0.42, brightness: 0.86)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    } + ["#9AA3AD", "#5C6670"]

    public static func background(_ text: String?) -> String? {
        guard let text, text.count == 7, text.hasPrefix("#"), UInt32(text.dropFirst(), radix: 16) != nil else { return nil }
        return text.uppercased()
    }

    public static func color(forKey id: String) -> String {
        let hue = Double((seed(id) >> 16) % 360) / 360
        let (r, g, b) = rgb(hue: hue, saturation: 0.42, brightness: 0.86)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    public static let rings = ["#FF6B6B", "#4D96FF", "#FFD93D", "#6BCB77", "#B983FF", "#FF9F45", "#2EC4B6", "#F15BB5"]

    public static func ring(avoiding used: [String?]) -> String {
        let worn = used.compactMap { $0?.uppercased() }
        return rings.min { a, b in
            let ca = worn.filter { $0 == a }.count, cb = worn.filter { $0 == b }.count
            return ca != cb ? ca < cb : rings.firstIndex(of: a)! < rings.firstIndex(of: b)!
        } ?? rings[0]
    }

    public static func rings(filling devices: [(device: String, added: UInt64, color: String?)]) -> [String: String] {
        var worn = devices.map(\.color)
        var plan: [String: String] = [:]
        for device in devices.filter({ $0.color == nil }).sorted(by: { ($0.added, $0.device) < ($1.added, $1.device) }) {
            let next = ring(avoiding: worn)
            plan[device.device] = next
            worn.append(next)
        }
        return plan
    }

    nonisolated(unsafe) public static var word: (String) -> String = { $0 }
    nonisolated(unsafe) public static var namePattern: () -> String = { "%1$@ %2$@" }

    public static func displayName(_ animal: String) -> String { word(animal) }

    public static func madeUpName() -> (name: String, animal: String) {
        madeUpName(adjective: adjectives.randomElement()!, animal: names.randomElement()!)
    }

    static func madeUpName(adjective: String, animal: String) -> (name: String, animal: String) {
        (String(format: namePattern(), word(adjective), word(animal)), animal)
    }

    private static let adjectives = ["Sunny", "Lucky", "Brave", "Cosy", "Swift", "Merry", "Clever", "Gentle", "Bouncy", "Sleepy", "Jolly", "Mighty"]

    private static func seed(_ id: String) -> UInt64 {
        id.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    }

    private static func rgb(hue: Double, saturation s: Double, brightness v: Double) -> (Double, Double, Double) {
        let h = hue * 6, i = floor(h), f = h - i
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        switch Int(i) % 6 {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }
}

extension OnlinePlayer {
    public var avatarEmoji: String? {
        guard let id = key.p2p else { return nil }
        if case .animal(let name) = avatar { return AvatarAnimals.emoji(name) }
        return AvatarAnimals.emoji(AvatarAnimals.animal(forKey: id))
    }
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
