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
        public var name: String? = nil
        /// The profile's animal when it has no picture.
        public var animal: String? = nil
        /// The background chosen for the avatar, nil for the one derived from the player.
        public var color: String? = nil
        /// Edited while another profile played: the online player takes it when the profile next plays.
        public var pendingName: String? = nil
        public var pendingPicture: Bool? = nil
        /// Moved from Lynx to Cat before the player friends see was (`AvatarAnimals.choseCatFace`).
        public var pendingCat: Bool? = nil
    }

    /// The app renames its own player record (the launcher's player list belongs to the app). Set by ProfileSync and ProfileSwitch.
    public var renamePlayer: ((_ id: String, _ name: String) -> Void)?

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
    private var defaultHasIdentity = false
    private var binding: Task<Void, Never>?
    private static let listKey = "profiles.online", currentKey = "profiles.current", askKey = "profiles.askAtLaunch"
    private static let catFaceKey = "profiles.lynxIsCat"

    public init(defaults: UserDefaults = .standard, root: URL = OnlineStores.appFolder(), p2p: P2PFriends = .shared) {
        self.defaults = defaults
        self.root = root
        self.p2p = p2p
        profiles = defaults.data(forKey: Self.listKey).flatMap { try? JSONDecoder().decode([String: Profile].self, from: $0) } ?? [:]
        current = defaults.string(forKey: Self.currentKey) ?? Self.defaultID
        askAtLaunch = defaults.bool(forKey: Self.askKey)
        if !defaults.bool(forKey: Self.catFaceKey), profiles.values.contains(where: { AvatarAnimals.choseCatFace($0.animal) }) {
            for (id, profile) in profiles where AvatarAnimals.choseCatFace(profile.animal) {
                profiles[id]?.animal = "Cat"
                profiles[id]?.pendingCat = true
            }
            save()
        }
        defaultHasIdentity = hasIdentity(Self.defaultID)
        if !defaultHasIdentity, profiles[Self.defaultID]?.mode == .online {
            profiles[Self.defaultID]?.mode = .local
            save()
        }
    }

    // MARK: Reading

    /// A profile plays online once it was made online or went online. The default profile starts local-only on a new install
    /// and keeps the online player an earlier version made: online play begins when the player creates or links one.
    public func mode(_ id: String) -> Mode { profiles[id]?.mode ?? (id == Self.defaultID && defaultHasIdentity ? .online : .local) }

    public func hasIdentity(_ id: String) -> Bool {
        profiles[id]?.person != nil
            || FileManager.default.fileExists(atPath: folder(id).appendingPathComponent("burrow/v1", isDirectory: true).path)
    }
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

    /// What a profile's look derives from: its online player's person once known, the same key friends, rooms and the game's
    /// picture use (so the colour behind the animal is one colour everywhere), else the profile id.
    public func shownName(_ id: String, launcher: String) -> String {
        guard isOnline(id), let profile = profiles[id] else { return launcher }
        return profile.pendingName ?? profile.name ?? launcher
    }

    public func lookKey(_ id: String) -> String { (isOnline(id) ? profiles[id]?.person : nil) ?? id }
    public func animal(_ id: String) -> String { profiles[id]?.animal ?? AvatarAnimals.animal(forKey: lookKey(id)) }
    public func color(_ id: String) -> String { profiles[id]?.color ?? AvatarAnimals.color(forKey: lookKey(id)) }

    public func chosenColor(_ id: String) -> String? { profiles[id]?.color }

    public func setColor(_ id: String, _ color: String?) {
        var profile = profiles[id] ?? Profile(mode: mode(id))
        profile.color = AvatarAnimals.background(color)
        profiles[id] = profile
        save()
    }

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
        let previous = binding
        let task = Task { @MainActor [weak self] in
            await previous?.value
            guard let self else { return }
            let id = self.current
            await self.p2p.rebind(folder: self.folder(id), service: self.service(id), offline: !self.isOnline(id))
        }
        binding = task
        await task.value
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

    // MARK: One name and one picture

    /// The profile manager renamed a profile. An online profile's name is its online player's: it goes out to friends now when
    /// the profile plays, else when it next plays.
    public func renamed(_ id: String, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isOnline(id), !name.isEmpty else { return }
        var profile = profiles[id] ?? Profile(mode: .online)
        if id == current, p2p.ready {
            profile.name = name
            profiles[id] = profile
            save()
            guard p2p.name != name else { return }
            Task { await p2p.setName(name) }
        } else {
            profile.pendingName = name
            profiles[id] = profile
            save()
        }
    }

    /// The profile manager changed an online profile's picture while another profile plays: shared when it next plays.
    public func pictureChangedLater(_ id: String) {
        guard isOnline(id), id != current || !p2p.ready else { return }
        var profile = profiles[id] ?? Profile(mode: .online)
        profile.pendingPicture = true
        profiles[id] = profile
        save()
    }

    /// The current online profile's player as Burrow has it (each refresh): its name and picture are the profile's, the
    /// same record friends see. Edits made while the profile was not playing go out first instead.
    public func adoptOnline(name: String, picture: Data?, animal: String?, color: String? = nil) {
        let id = current
        guard isOnline(id), !name.isEmpty else { return }
        if profiles[id]?.name != name {
            var named = profiles[id] ?? Profile(mode: .online)
            named.name = name
            profiles[id] = named
            save()
        }
        var profile = profiles[id] ?? Profile(mode: .online)
        if let pending = profile.pendingName {
            profile.pendingName = nil
            profile.name = pending
            profiles[id] = profile
            save()
            if pending != name { Task { await p2p.setName(pending) } }
        } else if known.first(where: { $0.id == id })?.name != name {
            renamePlayer?(id, name)
        }
        if profile.pendingPicture == true {
            profile.pendingPicture = nil
            profiles[id] = profile
            save()
            Task { await shareCurrentPicture() }
            return
        }
        if profile.pendingCat == true {
            profile.pendingCat = nil
            profiles[id] = profile
            save()
            if picture == nil, AvatarAnimals.choseCatFace(animal) {
                Task { await p2p.setAvatar(animal: "Cat") }
                return
            }
        }
        if profiles[id]?.color != AvatarAnimals.background(color) { setColor(id, color) }
        if let picture {
            if self.picture(id).flatMap({ try? Data(contentsOf: $0) }) != picture { setPicture(id, jpeg: picture) }
        } else if let animal {
            if profiles[id]?.animal != animal { setAnimal(id, animal) }
            if self.picture(id) != nil { setPicture(id, jpeg: nil) }
        }
    }

    public func choosePicture(_ id: String, animal: String, photo: Data?) {
        setAnimal(id, animal)
        setPicture(id, jpeg: photo)
        shareNowOrLater(id) { await $0.shareCurrentPicture() }
    }

    public func chooseColor(_ id: String, _ color: String) {
        setColor(id, color)
        shareNowOrLater(id) { await $0.p2p.setAvatarColor(color) }
    }

    public func setOnline(_ id: String, _ online: Bool) {
        guard isOnline(id) != online else { return }
        Task { if online { await goOnline(id) } else { await goLocal(id) } }
    }

    public func shareCurrentPicture() async {
        let id = current
        guard isOnline(id), p2p.ready else {
            OnlineLog.note("profiles", "picture of \(id) kept here: \(isOnline(id) ? "its online player is not open" : "it plays offline")")
            return
        }
        if let url = picture(id), let data = try? Data(contentsOf: url), let small = AvatarSquare.jpeg(data) {
            _ = await p2p.setPicture(small)
        } else {
            await p2p.setAvatar(animal: animal(id))
        }
        if let color = chosenColor(id) { await p2p.setAvatarColor(color) }
    }

    private func shareNowOrLater(_ id: String, _ share: @escaping @MainActor (OnlineProfiles) async -> Void) {
        guard id == current, p2p.ready else { pictureChangedLater(id); return }
        Task { await share(self) }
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
        environment.merge(RoomProfile.environment(name: name, picture: picture(current), animal: animal(current), color: color(current),
                                                  ring: p2p.devices.first(where: \.this)?.color, in: folder(current))) { _, new in new }
        return environment
    }

    /// What a game started now adds for the profile that plays: the save sync names of every profile, and the profile's name
    /// and picture as the user's (DM_USER itself is the launcher's, from its own selected profile).
    public func launchEnvironment() -> [String: String] {
        guard let me = known.first(where: { $0.id == current }) else { return [:] }
        return gameEnvironment(name: me.name, slot: me.slot, slots: known.map { ($0.id, $0.slot) })
    }

    /// Every profile saved from this version on is past the move from Lynx to Cat.
    private func save() {
        if let data = try? JSONEncoder().encode(profiles) { defaults.set(data, forKey: Self.listKey) }
        defaults.set(true, forKey: Self.catFaceKey)
    }

    private static func safe(_ id: String) -> String {
        String(id.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" ? Character($0) : "_" })
    }
}
