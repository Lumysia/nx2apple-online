import BurrowModel
import Foundation

@MainActor
public final class OnlineProfiles: ObservableObject {
    public enum Mode: String, Codable, Sendable { case online, local }

    public struct Profile: Codable, Equatable, Sendable {
        public var mode: Mode
        public var person: String? = nil
        public var name: String? = nil
        public var animal: String? = nil
        public var color: String? = nil
        public var pendingName: String? = nil
        public var pendingPicture: Bool? = nil
        public var pendingCat: Bool? = nil
    }

    public var renamePlayer: ((_ id: String, _ name: String) -> Void)?

    public static let shared = OnlineProfiles()
    public static let defaultID = "default"

    @Published public private(set) var current: String
    @Published public private(set) var profiles: [String: Profile]
    @Published public var askAtLaunch: Bool { didSet { defaults.set(askAtLaunch, forKey: Self.askKey) } }

    public struct Known: Equatable, Sendable {
        public let id: String, slot: Int, name: String
        public init(id: String, slot: Int, name: String) { self.id = id; self.slot = slot; self.name = name }
    }
    @Published public private(set) var known: [Known] = []

    public func update(_ list: [Known]) { if list != known { known = list } }

    private let defaults: UserDefaults
    private let root: URL
    private let p2p: P2PFriends
    private var defaultHasIdentity = false
    private var binding: Task<Void, Never>?
    private static let listKey = "profiles.online", currentKey = "profiles.current", askKey = "profiles.askAtLaunch"
    private static let catFaceKey = "profiles.lynxIsCat"

    public init(defaults: UserDefaults = .standard, root: URL = AppFolders.data(), p2p: P2PFriends = .shared) {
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

    public func mode(_ id: String) -> Mode { profiles[id]?.mode ?? (id == Self.defaultID && defaultHasIdentity ? .online : .local) }

    public func hasIdentity(_ id: String) -> Bool {
        profiles[id]?.person != nil
            || FileManager.default.fileExists(atPath: folder(id).appendingPathComponent("burrow/v1", isDirectory: true).path)
    }
    public func isOnline(_ id: String) -> Bool { mode(id) == .online }
    public var currentIsOnline: Bool { isOnline(current) }

    public func folder(_ id: String) -> URL {
        id == Self.defaultID ? root : root.appendingPathComponent("profiles", isDirectory: true).appendingPathComponent(Self.safe(id), isDirectory: true)
    }

    public func service(_ id: String) -> String? {
        id == Self.defaultID ? nil : "\(Bundle.main.bundleIdentifier ?? "nx2a-online").burrow.\(Self.safe(id))"
    }

    public func picture(_ id: String) -> URL? {
        let url = folder(id).appendingPathComponent("profile-picture.jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func shownName(_ id: String, launcher: String) -> String {
        guard isOnline(id), let profile = profiles[id] else { return launcher }
        return profile.pendingName ?? profile.name ?? launcher
    }

    public func lookKey(_ id: String) -> String { (isOnline(id) ? profiles[id]?.person : nil) ?? id }
    public func animal(_ id: String) -> String { profiles[id]?.animal ?? Look.animal(forKey: lookKey(id)) }
    public func color(_ id: String) -> String { profiles[id]?.color ?? Look.color(forKey: lookKey(id)) }

    public func chosenColor(_ id: String) -> String? { profiles[id]?.color }

    public func setColor(_ id: String, _ color: String?) {
        var profile = profiles[id] ?? Profile(mode: mode(id))
        profile.color = Look.background(color)
        profiles[id] = profile
        save()
    }

    public func switchTo(_ id: String) async {
        guard id != current else { return }
        current = id
        defaults.set(id, forKey: Self.currentKey)
        await bindIdentity()
    }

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

    public func goOnline(_ id: String) async {
        var profile = profiles[id] ?? Profile(mode: .online)
        profile.mode = .online
        profiles[id] = profile
        save()
        if id == current { await bindIdentity() }
    }

    public func goLocal(_ id: String) async {
        if id == current, isOnline(id) { await p2p.forget() }
        var profile = profiles[id] ?? Profile(mode: .local)
        profile.mode = .local
        profile.person = nil
        profiles[id] = profile
        save()
        if id == current { await bindIdentity() }
    }

    public func remove(_ id: String) async {
        guard id != Self.defaultID else { return }
        if id == current { await switchTo(Self.defaultID) }
        profiles[id] = nil
        save()
        try? FileManager.default.removeItem(at: folder(id))
    }

    public func noteCurrentPerson(_ person: String?) {
        guard let person, isOnline(current), profiles[current]?.person != person else { return }
        var profile = profiles[current] ?? Profile(mode: .online)
        profile.person = person
        profiles[current] = profile
        save()
    }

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

    public func pictureChangedLater(_ id: String) {
        guard isOnline(id), id != current || !p2p.ready else { return }
        var profile = profiles[id] ?? Profile(mode: .online)
        profile.pendingPicture = true
        profiles[id] = profile
        save()
    }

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
                Task { await p2p.setAvatar(preset: "Cat") }
                return
            }
        }
        if profiles[id]?.color != Look.background(color) { setColor(id, color) }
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
            await p2p.setAvatar(preset: animal(id))
        }
        if let color = chosenColor(id) { await p2p.setAvatarColor(color) }
    }

    private func shareNowOrLater(_ id: String, _ share: @escaping @MainActor (OnlineProfiles) async -> Void) {
        guard id == current, p2p.ready else { pictureChangedLater(id); return }
        Task { await share(self) }
    }

    func saveStem(_ id: String) -> String? {
        guard isOnline(id), let person = profiles[id]?.person else { return nil }
        return "p_" + VlanBridge.networkAccountID(person: person)
    }

    public func saveSyncUsers(slots: [(id: String, slot: Int)]) -> String {
        var entries = Array(repeating: SaveSyncUsers.Entry.slotName, count: 8)
        for (id, slot) in slots where (1...8).contains(slot) {
            if !isOnline(id) { entries[slot - 1] = .off; continue }
            guard let stem = saveStem(id) else { continue }
            entries[slot - 1] = .named(stem, old: slot == 1 ? "save" : "save_user\(slot)")
        }
        return SaveSyncUsers.value(entries)
    }

    public func gameEnvironment(name: String, slot: Int, slots: [(id: String, slot: Int)]) -> [String: String] {
        var environment: [String: String] = [:]
        let sync = saveSyncUsers(slots: slots)
        if !sync.isEmpty { environment[SaveSyncUsers.key] = sync }
        environment.merge(RoomProfile.environment(name: name, picture: picture(current), animal: animal(current), color: color(current),
                                                  ring: p2p.devices.first(where: \.this)?.color, in: folder(current))) { _, new in new }
        return environment
    }

    public func launchEnvironment() -> [String: String] {
        guard let me = known.first(where: { $0.id == current }) else { return [:] }
        return gameEnvironment(name: me.name, slot: me.slot, slots: known.map { ($0.id, $0.slot) })
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) { defaults.set(data, forKey: Self.listKey) }
        defaults.set(true, forKey: Self.catFaceKey)
    }

    private static func safe(_ id: String) -> String {
        String(id.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" ? Character($0) : "_" })
    }
}
