import Foundation

/// What NX2Apple Online keeps for each of the device's player profiles, beside the launcher's own profile list (the Mac's
/// PlayerProfileStore, the iPhone's ShellPlayerProfile; a profile there has an id, a user slot 1...8 and a name): whether it plays
/// online, with which online identity (a Burrow identity of its own: data folder and keychain service), its picture, and which
/// profile plays now. Switching profile switches the online identity with it (P2PFriends.rebind).
///
/// The default profile keeps the identity, folders and keychain items NX2Apple Online had before profiles, so nothing changes
/// for a player who never adds one.
@MainActor
public final class OnlineProfiles: ObservableObject {
    public enum Mode: String, Codable, Sendable { case online, local }

    public struct Profile: Codable, Equatable, Sendable {
        public var mode: Mode
        /// The online player's person id, once known (the save sync names files after it).
        public var person: String? = nil
        /// The profile's animal when it has no picture.
        public var animal: String? = nil
    }

    public static let shared = OnlineProfiles()
    /// The upstream stores' id of the default profile (slot 1) on the Mac and the iPhone.
    public static let defaultID = "default"

    @Published public private(set) var current: String
    @Published public private(set) var profiles: [String: Profile]
    @Published public var askAtLaunch: Bool { didSet { defaults.set(askAtLaunch, forKey: Self.askKey) } }

    /// A profile of the launcher's own list (id, user slot 1...8, shown name), as the launcher last reported it.
    public struct Known: Equatable, Sendable {
        public let id: String, slot: Int, name: String
        public init(id: String, slot: Int, name: String) { self.id = id; self.slot = slot; self.name = name }
    }
    @Published public private(set) var known: [Known] = []

    /// The launcher reports its profile list whenever it changes (and at start), so games and the save sync know who is who.
    public func update(_ list: [Known]) { if list != known { known = list } }

    private let defaults: UserDefaults
    private let root: URL
    private let p2p: P2PFriends
    private static let listKey = "profiles.online", currentKey = "profiles.current", askKey = "profiles.askAtLaunch"

    public init(defaults: UserDefaults = .standard, root: URL = NextendoStores.appFolder(), p2p: P2PFriends = .shared) {
        self.defaults = defaults
        self.root = root
        self.p2p = p2p
        profiles = defaults.data(forKey: Self.listKey).flatMap { try? JSONDecoder().decode([String: Profile].self, from: $0) } ?? [:]
        current = defaults.string(forKey: Self.currentKey) ?? Self.defaultID
        askAtLaunch = defaults.bool(forKey: Self.askKey)
    }

    // MARK: Reading

    /// A profile plays online unless it was made or turned local-only. The default profile is online, as before profiles.
    public func mode(_ id: String) -> Mode { profiles[id]?.mode ?? (id == Self.defaultID ? .online : .local) }
    public func isOnline(_ id: String) -> Bool { mode(id) == .online }
    public var currentIsOnline: Bool { isOnline(current) }

    /// The profile's own folder: its online identity's data and its picture. The default profile's is the app folder itself.
    public func folder(_ id: String) -> URL {
        id == Self.defaultID ? root : root.appendingPathComponent("profiles", isDirectory: true).appendingPathComponent(Self.safe(id), isDirectory: true)
    }

    /// The keychain service of the profile's identity (nil: the one used before profiles).
    public func service(_ id: String) -> String? {
        id == Self.defaultID ? nil : "\(Bundle.main.bundleIdentifier ?? "nx2a-online").burrow.\(Self.safe(id))"
    }

    public func picture(_ id: String) -> URL? {
        let url = folder(id).appendingPathComponent("profile-picture.jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func animal(_ id: String) -> String { profiles[id]?.animal ?? AvatarAnimals.animal(forKey: id) }
    public func color(_ id: String) -> String { AvatarAnimals.color(forKey: id) }

    // MARK: Changing

    /// Plays as `id` from now on: its online identity replaces the current one (a local-only profile closes it).
    public func switchTo(_ id: String) async {
        guard id != current else { return }
        current = id
        defaults.set(id, forKey: Self.currentKey)
        await bindIdentity()
    }

    /// Opens the current profile's identity (at launch, and after a switch). Local-only profiles open none.
    public func bindIdentity() async {
        await p2p.rebind(folder: folder(current), service: service(current), offline: !isOnline(current))
    }

    /// Makes a new profile's record (the launcher made the profile in its own store first).
    public func add(_ id: String, mode: Mode, animal: String? = nil, picture: Data? = nil) {
        profiles[id] = Profile(mode: mode, person: nil, animal: animal)
        save()
        if let picture { setPicture(id, jpeg: picture) }
    }

    public func setPicture(_ id: String, jpeg: Data?) {
        let url = folder(id).appendingPathComponent("profile-picture.jpg")
        if let jpeg {
            try? FileManager.default.createDirectory(at: folder(id), withIntermediateDirectories: true)
            try? jpeg.write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        objectWillChange.send()
    }

    public func setAnimal(_ id: String, _ animal: String) {
        var profile = profiles[id] ?? Profile(mode: mode(id))
        profile.animal = animal
        profiles[id] = profile
        save()
    }

    /// Lets a local-only profile play online: the Friends page then offers to make its player or link it from another device.
    public func goOnline(_ id: String) async {
        var profile = profiles[id] ?? Profile(mode: .online)
        profile.mode = .online
        profiles[id] = profile
        save()
        if id == current { await bindIdentity() }
    }

    /// Makes an online profile local-only on this device: this device leaves the profile's online player (the player and its
    /// other devices stay), and its saves stop syncing.
    public func goLocal(_ id: String) async {
        if id == current, isOnline(id) { await p2p.forget() }
        var profile = profiles[id] ?? Profile(mode: .local)
        profile.mode = .local
        profile.person = nil
        profiles[id] = profile
        save()
        if id == current { await bindIdentity() }
    }

    /// The launcher removed a profile: its record, picture and identity folder go too (this device leaves its player first).
    public func remove(_ id: String) async {
        guard id != Self.defaultID else { return }
        if id == current { await switchTo(Self.defaultID) }
        profiles[id] = nil
        save()
        try? FileManager.default.removeItem(at: folder(id))
    }

    /// Remembers who the current profile is online once its player is ready (called by the apps when P2PFriends is ready).
    public func noteCurrentPerson(_ person: String?) {
        guard let person, isOnline(current), profiles[current]?.person != person else { return }
        var profile = profiles[current] ?? Profile(mode: .online)
        profile.person = person
        profiles[current] = profile
        save()
    }

    // MARK: The game's environment

    /// DM_SAVE_SYNC_USERS for the device's profiles by slot: an online profile syncs under its player ("p_<hash>"; the default
    /// profile takes over its file from before profiles), a local-only one does not sync, an unknown slot keeps the old name.
    public func saveSyncUsers(slots: [(id: String, slot: Int)]) -> String {
        var entries = Array(repeating: "", count: 8)
        for (id, slot) in slots where (1...8).contains(slot) {
            if !isOnline(id) { entries[slot - 1] = "-"; continue }
            guard let person = profiles[id]?.person else { continue }
            let stem = "p_" + VlanBridge.networkAccountID(person: person)
            entries[slot - 1] = slot == 1 ? stem + ":save" : stem + ":save_user\(slot)"
        }
        while entries.last == "" { entries.removeLast() }
        return entries.joined(separator: ",")
    }

    /// The environment a game starts with for the current profile: its slot as user 1's preselection is the launcher's
    /// (DM_USER); this adds the save sync names and, outside rooms too, the profile's name and picture as the user's.
    public func gameEnvironment(name: String, slot: Int, slots: [(id: String, slot: Int)]) -> [String: String] {
        var environment: [String: String] = [:]
        let sync = saveSyncUsers(slots: slots)
        if !sync.isEmpty { environment["DM_SAVE_SYNC_USERS"] = sync }
        #if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
        environment.merge(RoomProfile.environment(name: name, picture: picture(current), animal: animal(current), color: color(current),
                                                  in: folder(current))) { _, new in new }
        #endif
        return environment
    }

    /// What a game started now adds for the profile that plays: the save sync names of every profile, and the profile's name
    /// and picture as the user's (DM_USER itself is the launcher's, from its own selected profile).
    public func launchEnvironment() -> [String: String] {
        guard let me = known.first(where: { $0.id == current }) else { return [:] }
        return gameEnvironment(name: me.name, slot: me.slot, slots: known.map { ($0.id, $0.slot) })
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) { defaults.set(data, forKey: Self.listKey) }
    }

    private static func safe(_ id: String) -> String {
        String(id.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" ? Character($0) : "_" })
    }
}
