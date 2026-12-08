import Foundation
import BurrowKit

public enum OnlineAvatar: Equatable, Hashable, Sendable {
    case animal(String)
    case picture(String)

    /// The profile field (Burrow 0.33: the app keeps its own fields) with the player's animal, as the picker names it ("Otter").
    public static let animalField = "nx2a.animal"

    /// A picture when the profile has one, else the animal of its fields; nil when it has neither (a friend on Burrow 0.32 or
    /// older, or another app): the apps then draw their own fallback.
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

    /// Animals other Burrow apps may set that the picker does not offer: shown as themselves, never as another animal.
    /// (`all` stays as it is: a player without a chosen animal gets one from it by key, and that must not change.)
    static let known: [(name: String, emoji: String)] = [
        ("Lynx", "🐆"), ("Dog", "🐶"), ("Bear", "🐻"), ("Frog", "🐸"), ("Tiger", "🐯"), ("Lion", "🦁"), ("Monkey", "🐵"),
        ("Mouse", "🐭"), ("Hamster", "🐹"), ("Chick", "🐥"), ("Unicorn", "🦄"), ("Whale", "🐳"), ("Octopus", "🐙"),
        ("Duck", "🦆"), ("Sloth", "🦥"), ("Raccoon", "🦝"), ("Cow", "🐮"), ("Pig", "🐷"), ("Wolf", "🐺"), ("Bee", "🐝"),
    ]

    /// The animals a player can choose (the app's own list since Burrow 0.33 left animals to apps).
    public static var names: [String] { all.map(\.name) }

    /// The animal's emoji, matched without regard to case ("cat" from a command line is Cat). Nil for a name no list has:
    /// the apps then show the player's initial, never a different animal.
    public static func emoji(_ name: String) -> String? {
        (all + known).first { $0.name.caseInsensitiveCompare(name) == .orderedSame }?.emoji
    }

    /// Lynx used to be drawn as 🐱, which is Cat's face now: a player who chose Lynx then chose that face, and is moved to Cat
    /// once (`OnlineProfiles`, which also sets it on the player friends see).
    static func choseCatFace(_ animal: String?) -> Bool { animal?.caseInsensitiveCompare("Lynx") == .orderedSame }

    public static func animal(inName name: String) -> String? {
        let last = name.split(separator: " ").last.map(String.init) ?? ""
        return emoji(last) == nil ? nil : last
    }

    public static func animal(forKey id: String) -> String { all[Int(seed(id) % UInt64(all.count))].name }

    /// The background colours a player can choose for their avatar, in the same soft tones as the derived ones.
    public static let backgrounds: [String] = (0..<12).map { step in
        let (r, g, b) = rgb(hue: Double(step) / 12, saturation: 0.42, brightness: 0.86)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    } + ["#9AA3AD", "#5C6670"]

    /// A colour as the profile field carries it ("#RRGGBB"), or nil for anything else.
    public static func background(_ text: String?) -> String? {
        guard let text, text.count == 7, text.hasPrefix("#"), UInt32(text.dropFirst(), radix: 16) != nil else { return nil }
        return text.uppercased()
    }

    public static func color(forKey id: String) -> String {
        let hue = Double((seed(id) >> 16) % 360) / 360
        let (r, g, b) = rgb(hue: hue, saturation: 0.42, brightness: 0.86)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    /// The ring colours of a player's devices (each device has its own, chosen at linking, changeable in the device list).
    public static let rings = ["#FF6B6B", "#4D96FF", "#FFD93D", "#6BCB77", "#B983FF", "#FF9F45", "#2EC4B6", "#F15BB5"]

    /// A ring for a new device: the first one no other device wears, else the least worn.
    public static func ring(avoiding used: [String?]) -> String {
        let worn = used.compactMap { $0?.uppercased() }
        return rings.min { a, b in
            let ca = worn.filter { $0 == a }.count, cb = worn.filter { $0 == b }.count
            return ca != cb ? ca < cb : rings.firstIndex(of: a)! < rings.firstIndex(of: b)!
        } ?? rings[0]
    }

    /// Rings for the devices that have none (linked before rings), oldest first, each the least worn so far. Every device
    /// works out the same plan from the same list, so the keeper can fill in all of them and any device its own.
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

    public static func madeUpName() -> String {
        "\(adjectives.randomElement()!) \(names.randomElement()!)"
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
        if case .animal(let name) = avatar { return AvatarAnimals.emoji(name) }   // unknown: nil, the initial shows
        return AvatarAnimals.emoji(AvatarAnimals.animal(forKey: id))
    }
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }
}
