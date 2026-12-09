import Foundation
import BurrowKit
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

public struct OnlineDevice: Equatable, Sendable, Identifiable {
    public var device: String
    public var label: String
    public var added: UInt64
    public var this: Bool
    public var keeper: Bool
    /// When this device last saw it (unix seconds, 0 never); now while connected.
    public var lastSeen: UInt64 = 0
    /// The device's ring colour ("#RRGGBB"): around the player's picture in games played from it.
    public var color: String?

    public init(device: String, label: String, added: UInt64, this: Bool, keeper: Bool, lastSeen: UInt64 = 0, color: String? = nil) {
        self.color = color
        self.device = device
        self.label = label
        self.added = added
        self.this = this
        self.keeper = keeper
        self.lastSeen = lastSeen
    }

    public var id: String { device }
}

@MainActor
public final class P2PFriends: ObservableObject {
    public enum Phase: Equatable, Sendable {
        case closed, opening, needsSetup, ready, removed
        case failed(String)
    }

    public struct Linking: Equatable, Sendable {
        public var code = ""
        public var link = ""
        public var words: [String] = []
        /// This side said the words match; the link finishes when the other side says so too.
        public var confirmed = false
    }

    public static let shared = P2PFriends()

    @Published public private(set) var phase: Phase = .closed
    @Published public private(set) var me: OnlinePlayer?
    @Published public private(set) var invite = ""
    @Published public private(set) var list = FriendList()
    @Published public private(set) var blocked: [OnlinePlayer] = []
    @Published public private(set) var devices: [OnlineDevice] = []
    @Published public private(set) var keeper = false
    @Published public private(set) var recoveryPhrase: String?
    @Published public private(set) var linking: Linking?
    /// A device was just linked (on this side): the apps say so until the player moves on.
    @Published public var justLinked = false
    @Published public private(set) var busy = false
    @Published public var notice: OnlineNotice?
    @Published public internal(set) var room: OnlineRoom?
    @Published public internal(set) var roomActivity: RoomActivity = .idle
    /// A room link opened on a device that has no player yet. The apps show the player setup while it is set, and once the
    /// player exists the room is joined and its game started (OnlineLinks.join), so a room never starts a game without it.
    @Published public internal(set) var awaitingPlayer: String?
    /// Rooms the player's other devices host, for roomOffers.
    @Published public internal(set) var ownRoomOffers: [OpenRoomOffer] = []
    /// Chats (P2PChat.swift): the list with unread counts, the messages read in so far per person, the one on screen.
    @Published public internal(set) var chatList: [ChatConversation] = []
    @Published public internal(set) var chats: [String: [ChatMessage]] = [:]
    @Published public internal(set) var chatError: String?
    @Published public internal(set) var groups: [ChatGroup] = []
    /// Received files on their way (P2PChat.swift), by attachment id.
    @Published public internal(set) var chatTransfers: [String: ChatTransfer] = [:]
    var chatDownloads: [String: Task<Void, Never>] = [:]
    var chatHasEarlier: [String: Bool] = [:]
    var openChat: String?

    var burrow: Burrow?
    var bridge: VlanBridge?
    var roomKeeper: Task<Void, Never>?
    var linkPoller: Task<Void, Never>?
    var openedRoom: BurrowRoom?
    var ownPictureTried: Set<String> = []
    var ringsAsked: Set<String> = []
    var publicEvents: Task<Void, Never>?
    /// The public lobby on screen (P2PLobby.swift).
    @Published public internal(set) var lobby: [LobbyListing] = []
    @Published public internal(set) var lobbyWatching = false
    var lobbyWatch: BurrowLobbyWatch?
    var lobbyPump: Task<Void, Never>?
    var lobbyTickets: [String: BurrowListing] = [:]
    var lastShared: OnlinePresence?
    var lastSharedWithFriends: OnlinePresence?
    private var setup: BurrowSetup?
    private var opening: Task<Void, Never>?
    private var linkAnswer: CheckedContinuation<Bool, Never>?
    private lazy var linkUi = LinkUi(owner: self)
    private lazy var events = Events(owner: self)
    private(set) var folder: URL
    /// The keychain service of this identity's secrets (one per profile).
    private(set) var service: String?
    let defaults: UserDefaults
    private let live: Bool

    public init(folder: URL = OnlineStores.appFolder(), defaults: UserDefaults = .standard) {
        self.folder = folder
        self.defaults = defaults
        live = true
    }

    init(showing me: OnlinePlayer?, list: FriendList = FriendList(), phase: Phase = .ready, devices: [OnlineDevice] = [], recoveryPhrase: String? = nil) {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("p2p-sample")
        defaults = UserDefaults(suiteName: "p2p-sample") ?? .standard
        live = false
        self.me = me
        self.list = list
        self.phase = phase
        self.devices = devices
        self.keeper = true
        self.recoveryPhrase = recoveryPhrase
    }

    public var ready: Bool { phase == .ready }

    func opened(_ action: String) -> Burrow? {
        if let burrow { return burrow }
        OnlineLog.note("friends", "\(action): ignored, \(notOpenReason)")
        return nil
    }
    public var name: String { me?.name ?? "" }
    public var avatar: OnlineAvatar? { me?.avatar }

    /// The current profile plays local-only: no identity is opened.
    @Published public private(set) var offline = false
    private var profileApplied = false
    private var quitWatched = false
    #if canImport(UIKit) && !os(macOS)
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    /// While a room is open, ask iOS for background time so the node and the relay keep running through a short app switch.
    /// When it runs out iOS suspends the app: an unexpected end, so the host's room is kept for ten minutes.
    func holdRoomInBackground() {
        guard room != nil, backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "room") { [weak self] in
            MainActor.assumeIsolated { self?.releaseBackgroundTime() }
        }
    }

    func releaseBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
    #endif

    public func open() async {
        guard live else { return }
        if !profileApplied, self === P2PFriends.shared {
            // The first open follows the profile that plays (OnlineProfiles); the default profile keeps the folder above.
            profileApplied = true
            let profiles = OnlineProfiles.shared
            folder = profiles.folder(profiles.current)
            service = profiles.service(profiles.current)
            offline = !profiles.currentIsOnline
        }
        guard !offline else { return }
        if let opening { return await opening.value }
        guard phase == .closed || phase.failed else { return }
        let task = Task { await start() }
        opening = task
        await task.value
        opening = nil
    }

    private func start() async {
        #if os(macOS)
        if self === P2PFriends.shared, !quitWatched {
            quitWatched = true
            // Quitting the app is leaving the room on purpose (a crash or a forced end keeps it for a while instead).
            NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { P2PFriends.shared.leaveRoomForQuit() }
            }
            NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { P2PFriends.shared.catchUp() }
            }
        }
        #endif
        #if canImport(UIKit) && !os(macOS)
        if self === P2PFriends.shared, !quitWatched {
            quitWatched = true
            // A short switch to another app keeps the room: iOS gives the app some background time while a room is open.
            NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { P2PFriends.shared.holdRoomInBackground() }
            }
            NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    P2PFriends.shared.releaseBackgroundTime()
                    P2PFriends.shared.catchUp()
                }
            }
        }
        #endif
        phase = .opening
        do {
            let config = BurrowConfig(scheme: "nx2a-online", network: OnlineRelays.shared.network,
                                      data: folder.appendingPathComponent("burrow-data", isDirectory: true).path)
            switch try await openBurrow(storage: try storage(), events: events, config: config) {
            case .ready(let burrow): adopt(burrow)
            case .needsSetup(let setup):
                self.setup = setup
                phase = .needsSetup
            }
        } catch {
            phase = .failed(String(describing: error))
        }
    }

    private func storage() throws -> BurrowStorage {
        let place = folder.appendingPathComponent("burrow", isDirectory: true)
        let service = self.service ?? "\(Bundle.main.bundleIdentifier ?? "nx2a-online").burrow"
        #if os(macOS)
        return try AppleStorage(service: service, folder: place, secrets: .files)
        #else
        return try AppleStorage(service: service, folder: place)
        #endif
    }

    public func create(name: String? = nil) async {
        guard let setup else { OnlineLog.note("friends", "create: ignored, \(phase == .ready ? "a player is already open" : "setup is not ready (\(phase))")"); return }
        await work {
            let done = try await setup.create(label: Self.deviceLabel)
            self.recoveryPhrase = done.recoveryPhrase
            self.adopt(done.burrow)
            let chosen = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let name = chosen.isEmpty ? AvatarAnimals.madeUpName() : chosen
            let animal = AvatarAnimals.animal(inName: name) ?? AvatarAnimals.animal(forKey: self.me?.key.p2p ?? name)
            _ = try await done.burrow.setProfile(name: name, fields: [OnlineAvatar.animalField: animal])
            self.refresh()
        }
    }

    public func recover(phrase: String) async {
        guard let setup else { OnlineLog.note("friends", "recover: ignored, setup is not ready (\(phase))"); return }
        await work {
            let done = try await setup.recover(phrase: phrase, label: Self.deviceLabel)
            self.recoveryPhrase = done.recoveryPhrase
            self.adopt(done.burrow)
            if (try? done.burrow.me())?.profile == nil {
                let name = AvatarAnimals.madeUpName()
                let animal = AvatarAnimals.animal(inName: name) ?? "Otter"
                _ = try await done.burrow.setProfile(name: name, fields: [OnlineAvatar.animalField: animal])
                self.refresh()
            }
        }
    }

    /// Links this device to a player made on another device; `name` is what this device is called in the player's list
    /// (the device's own default, numbered if taken, when empty).
    public func linkThisDevice(name: String = "") async {
        guard let setup else { OnlineLog.note("friends", "link this device: ignored, setup is not ready (\(phase))"); return }
        let chosen = name.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(chosen.isEmpty ? Self.deviceLabel : chosen, forKey: Self.wantedLabelKey)
        linking = Linking()
        await work {
            let burrow = try await setup.linkThisDevice(ui: self.linkUi)
            self.linking = nil
            self.adopt(burrow)
        }
        linking = nil
    }

    public func addDevice(code: String, label: String = "", asKeeper: Bool = false) async {
        guard let burrow = opened("addDevice") else { return }
        linking = Linking(code: code)
        await work {
            try await burrow.addDevice(code: code, label: label.isEmpty ? Self.placeholderLabel : label, asKeeper: asKeeper, ui: self.linkUi,
                                       color: AvatarAnimals.ring(avoiding: self.devices.map(\.color)))
            self.justLinked = true
        }
        linking = nil
        refresh()
    }

    func showSample(linking: Linking) { self.linking = linking }

    func showSample(me: OnlinePlayer, invite: String, blocked: [OnlinePlayer]) {
        self.me = me
        self.invite = invite
        self.blocked = blocked
    }

    public func answerLink(_ same: Bool) {
        if same, linking != nil { linking?.confirmed = true }
        linkAnswer?.resume(returning: same)
        linkAnswer = nil
    }

    public func cancelLink() {
        answerLink(false)
        linking = nil
    }

    public func dismissRecoveryPhrase() { recoveryPhrase = nil }

    public func removeDevice(_ device: String) async {
        guard let burrow = opened("removeDevice") else { return }
        await work { try await burrow.removeDevice(device: device) }
        refresh()
    }

    public func renameDevice(_ device: String, label: String) async {
        guard let burrow = opened("renameDevice") else { return }
        await work { try await burrow.renameDevice(device: device, label: label) }
        refresh()
    }

    public func setName(_ name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let burrow = opened("setName") else { return }
        await work { _ = try await burrow.setProfile(name: String(name.prefix(32)), fields: self.ownFields(burrow)) }
        refresh()
    }

    /// An animal instead of a picture: the picture goes, the animal is kept in the profile's fields.
    public func setAvatar(animal: String) async {
        guard let burrow = opened("setAvatar"), AvatarAnimals.emoji(animal) != nil else { return }
        await work {
            var fields = self.ownFields(burrow)
            fields[OnlineAvatar.animalField] = animal
            _ = try await burrow.setProfile(name: self.name, fields: fields)
            if (try? burrow.me())?.profile?.picture != nil { _ = try await burrow.setPicture(bytes: nil) }
        }
        refresh()
    }

    /// Sets one of the app's own profile fields (`nx2a.<name>`); nil removes it. The name and the other fields stay.
    public func setProfileField(_ key: String, _ value: String?) async {
        guard let burrow = opened("setProfileField") else { return }
        await work {
            var fields = self.ownFields(burrow)
            fields[key] = value
            _ = try await burrow.setProfile(name: self.name, fields: fields)
        }
        refresh()
    }

    @discardableResult
    public func setPicture(_ data: Data) async -> Bool {
        guard let burrow = opened("setPicture"), !data.isEmpty, data.count <= Int(maxPicture()) else { return false }
        var done = false
        await work {
            _ = try await burrow.setPicture(bytes: data)
            done = true
        }
        refresh()
        return done
    }

    /// The player's own profile fields as Burrow has them, so a change to one keeps the others.
    private func ownFields(_ burrow: Burrow) -> [String: String] { (try? burrow.me())?.profile?.fields ?? [:] }

    public func picture(of avatar: OnlineAvatar?) -> URL? {
        guard case .picture(let hash) = avatar else { return nil }
        let url = pictures.appendingPathComponent(hash + ".img")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private var pictures: URL { folder.appendingPathComponent("avatars", isDirectory: true) }

    nonisolated static func bytes(hex: String) -> Data? {
        guard hex.count % 2 == 0 else { return nil }
        var data = Data(capacity: hex.count / 2)
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        return data
    }

    static let colorField = "nx2a.color"

    /// The background behind the avatar, one of `AvatarAnimals.backgrounds`, on every device and for every friend.
    public func setAvatarColor(_ color: String?) async {
        await setProfileField(Self.colorField, AvatarAnimals.background(color))
    }

    /// The profile that plays takes this player's name and picture (one record, OnlineProfiles.adoptOnline).
    private func adoptIdentity(_ me: OnlinePlayer) {
        let color = burrow.flatMap { try? $0.me() }?.profile?.fields[Self.colorField]
        switch me.avatar {
        case .picture(let hash)?:
            if let url = picture(of: me.avatar), let data = try? Data(contentsOf: url) {
                OnlineProfiles.shared.adoptOnline(name: me.name, picture: data, animal: nil, color: color)
            } else {
                OnlineProfiles.shared.adoptOnline(name: me.name, picture: nil, animal: nil, color: color)
                if !ownPictureTried.contains(hash), let bytes = Self.bytes(hex: hash) {
                    ownPictureTried.insert(hash)
                    Task { await keepPicture(bytes); refresh() }
                }
            }
        case .animal(let animal)?:
            OnlineProfiles.shared.adoptOnline(name: me.name, picture: nil, animal: animal, color: color)
        case nil:
            OnlineProfiles.shared.adoptOnline(name: me.name, picture: nil, animal: nil, color: color)
        }
    }

    private func keepPicture(_ hash: Data) async {
        let url = pictures.appendingPathComponent(hash.hex + ".img")
        guard !FileManager.default.fileExists(atPath: url.path), let burrow,
              let bytes = try? await burrow.picture(hash: hash) else { return }
        try? FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        try? bytes.write(to: url, options: .atomic)
        objectWillChange.send()
    }

    /// Back in front: Burrow redials friends and the player's devices and fetches what came meanwhile, so the lists are
    /// current at a glance.
    func catchUp() {
        guard let burrow else { return }
        Task {
            await burrow.catchUp()
            refresh()
        }
    }

    public func reload() async {
        await open()
        guard let burrow else { return }
        await burrow.catchUp()
        refresh()
    }

    @discardableResult
    public func sendRequest(invite link: String) async -> Bool {
        await open()
        guard let burrow else { notice = .unreachable; return false }
        guard readInvite(link: link) != nil else { notice = .notAnInvite; return false }
        guard readInvite(link: link)?.person != me?.key.p2p else { notice = .ownInvite; return false }
        var sent = false
        await work {
            _ = try await burrow.request(invite: link)
            sent = true
        }
        refresh()
        return sent
    }

    public func perform(_ action: FriendAction, on friend: OnlinePlayer) async {
        guard let id = friend.key.p2p, let burrow = opened("perform") else { return }
        await work {
            switch action {
            case .accept: try await burrow.accept(person: id)
            case .decline: try await burrow.decline(person: id)
            case .remove: try await burrow.remove(person: id)
            case .block: try await burrow.block(person: id)
            case .unblock: try await burrow.unblock(person: id)
            }
        }
        refresh()
    }

    /// The name this player calls a friend (their own profile name stays theirs).
    public func renameFriend(_ friend: OnlinePlayer, to name: String) async {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = friend.key.p2p, !name.isEmpty, let burrow = opened("renameFriend") else { return }
        await work { try burrow.renameFriend(person: id, name: String(name.prefix(32))) }
        refresh()
    }

    public func setMuted(_ muted: Bool, for friend: OnlinePlayer) async {
        guard let id = friend.key.p2p, let burrow = opened("setMuted") else { return }
        await work { try await burrow.mute(person: id, muted: muted) }
        refresh()
    }

    /// The player's settings Burrow keeps and syncs to all of their devices (0.33, newest change wins; keys `nx2a.<name>`).
    /// Nil before Burrow is open or when never set.
    public func setting(_ key: String) -> String? { localSettings.map { $0[key] } ?? burrow?.setting(key: key) }

    func setSetting(_ key: String, _ value: String?) {
        guard setting(key) != value else { return }
        if localSettings != nil { localSettings?[key] = value; return }
        guard let burrow else { return }
        do { try burrow.setSetting(key: key, value: value) } catch { notice = .friends(Self.reason(error)) }
    }

    /// Settings without Burrow, for samples and tests (nil: Burrow's).
    var localSettings: [String: String]?

    func settingsChangedElsewhere() { settingsSynced() }

    /// Called when Burrow opens and whenever another of the player's devices changed a setting (`BurrowEvent.synced`).
    var settingsObservers: [@MainActor () -> Void] = []

    private func settingsSynced() { for observer in settingsObservers { observer() } }

    /// Burrow notes on a friend (0.33: kept with the friend and synced to all of the player's devices, newest change wins).
    nonisolated static let nicknameNote = "nx2a.nickname", favoriteNote = "nx2a.favorite"
    /// Where this device kept nicknames and favourites before they were notes; moved into notes once (`moveMarksToNotes`).
    static let nicknamesKey = "p2p.nicknames", favoritesKey = "p2p.favorites"

    /// Calls a friend by a name of the player's own choosing, on all of the player's devices; an empty name goes back to theirs.
    public func setNickname(_ nickname: String, for friend: OnlinePlayer) {
        guard let id = friend.key.p2p, let burrow = opened("setNickname") else { return }
        let trimmed = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty || trimmed == friend.ownName ? nil : String(trimmed.prefix(64))
        do { try burrow.setFriendNote(person: id, key: Self.nicknameNote, value: value) } catch { notice = .friends(Self.reason(error)) }
        refresh()
    }

    public func setFavorite(_ favorite: Bool, for friend: OnlinePlayer) {
        guard let id = friend.key.p2p, let burrow = opened("setFavorite") else { return }
        do { try burrow.setFriendNote(person: id, key: Self.favoriteNote, value: favorite ? "1" : nil) } catch { notice = .friends(Self.reason(error)) }
        refresh()
    }

    /// The notes the old lists become: only for friends, and never over a note another device already set.
    nonisolated static func notesToMove(nicknames: [String: String], favorites: [String],
                                        friends: [String: [String: String]]) -> [(person: String, key: String, value: String)] {
        var notes: [(person: String, key: String, value: String)] = []
        for (person, nickname) in nicknames.sorted(by: { $0.key < $1.key }) where friends[person].map({ $0[nicknameNote] == nil }) == true {
            notes.append((person, nicknameNote, nickname))
        }
        for person in Set(favorites).sorted() where friends[person].map({ $0[favoriteNote] == nil }) == true {
            notes.append((person, favoriteNote, "1"))
        }
        return notes
    }

    /// What the player noted on a friend, on the friend as the apps show them.
    nonisolated static func apply(notes: [String: String], to player: inout OnlinePlayer) {
        player.favorite = notes[favoriteNote] == "1"
        player.nickname = notes[nicknameNote] ?? ""
    }

    /// Nicknames and favourites this device kept for itself before Burrow 0.33 become notes, so the player's other devices get
    /// them too. A note another device already has wins; the old lists go once moved.
    func moveMarksToNotes(_ burrow: Burrow) {
        let nicknames = defaults.dictionary(forKey: Self.nicknamesKey) as? [String: String] ?? [:]
        let favorites = defaults.stringArray(forKey: Self.favoritesKey) ?? []
        guard !nicknames.isEmpty || !favorites.isEmpty else { return }
        let friends = Dictionary(burrow.friends().map { ($0.person, $0.notes) }, uniquingKeysWith: { a, _ in a })
        var moved = true
        for note in Self.notesToMove(nicknames: nicknames, favorites: favorites, friends: friends) {
            if (try? burrow.setFriendNote(person: note.person, key: note.key, value: note.value)) == nil { moved = false }
        }
        if moved {
            defaults.removeObject(forKey: Self.nicknamesKey)
            defaults.removeObject(forKey: Self.favoritesKey)
        }
    }

    /// Shares what the player is doing. The player's own devices always get `presence` (rooms included, so another device
    /// can offer Join); friends get `friends` when given (the visibility setting), else the same.
    public func share(_ presence: OnlinePresence, friends: OnlinePresence? = nil) async {
        lastShared = presence
        lastSharedWithFriends = friends
        guard let burrow else { return }
        func message(_ presence: OnlinePresence) -> Presence {
            switch presence.status {
            case .offline: .offline
            case .online: .online
            case .playing: .playing(titleId: UInt64(presence.titleID, radix: 16) ?? 0, game: PresenceGame.encode(name: presence.game, version: presence.version),
                                    room: room.flatMap { $0.hosting && $0.isFor(presence.titleID) ? $0.link : nil })
            }
        }
        burrow.setPresence(presence: message(presence), friends: friends.map(message))
    }

    /// Closes this identity and opens another (a profile switch): its own data folder and keychain service. Nothing of the
    /// old identity stays on screen; the room, if any, is left.
    public func rebind(folder: URL, service: String?, offline: Bool = false) async {
        profileApplied = true
        guard folder != self.folder || service != self.service || offline != self.offline else { return }
        if let opening { await opening.value }
        OnlineLog.note("profiles", "switching the online player\(offline ? " (offline profile)" : "")")
        await switchRoom()
        if let burrow { try? await burrow.close() }
        burrow = nil
        setup = nil
        linking = nil
        linkAnswer?.resume(returning: false); linkAnswer = nil
        me = nil; invite = ""; list = FriendList(); blocked = []; devices = []; keeper = false
        recoveryPhrase = nil; notice = nil; awaitingPlayer = nil; ownRoomOffers = []; justLinked = false
        lastShared = nil; lastSharedWithFriends = nil
        clearChats()
        phase = .closed
        self.folder = folder
        self.service = service
        self.offline = offline
        await open()
    }

    public func forget() async {
        await switchRoom()
        if let burrow {
            var forgotten = false
            await work {
                try await burrow.forgetThisDevice()
                forgotten = true
            }
            guard forgotten else { return }
        }
        burrow = nil
        setup = nil
        try? FileManager.default.removeItem(at: pictures)
        try? FileManager.default.removeItem(at: chatFiles)
        clearChats()
        me = nil
        list = FriendList()
        blocked = []
        devices = []
        invite = ""
        phase = .closed
        await open()
    }

    func work(_ body: @escaping @MainActor () async throws -> Void) async {
        busy = true
        defer { busy = false }
        do {
            try await body()
            notice = nil
        } catch {
            notice = .friends(Self.reason(error))
            OnlineLog.note("friends", Self.reason(error))
        }
    }

    static func reason(_ error: Error) -> String {
        switch error as? BurrowError {
        case .Key(let message)?: message
        case .Inner(let message)?: message
        case nil: error.localizedDescription
        }
    }

    private func adopt(_ burrow: Burrow) {
        self.burrow = burrow
        setup = nil
        phase = .ready
        invite = (try? burrow.invite()) ?? ""
        moveMarksToNotes(burrow)
        refresh()
        settingsSynced()
        Task { await loadGroups(); await loadConversations() }
        resumeDownloads()
        if let lastShared { Task { await share(lastShared, friends: lastSharedWithFriends) } }
        if let link = awaitingPlayer {
            awaitingPlayer = nil
            notice = nil
            Task { await OnlineLinks.join(link, friends: self) }
        }
    }

    func refresh() {
        guard let burrow else { return }
        let mine = try? burrow.me()
        if mine?.removed == true { phase = .removed }
        // Only the identity of the profile that plays speaks for it (a switch changes the profile before this identity closes).
        let speaksForCurrent = self === P2PFriends.shared && folder == OnlineProfiles.shared.folder(OnlineProfiles.shared.current)
        if speaksForCurrent { OnlineProfiles.shared.noteCurrentPerson(mine?.person) }
        keeper = mine?.keeper ?? false
        let known = burrow.devices()
        nameThisDevice(known.map { (device: $0.device, label: $0.label, this: $0.this) })
        devices = known.map { OnlineDevice(device: $0.device, label: $0.label, added: $0.added, this: $0.this, keeper: $0.keeper, lastSeen: $0.lastSeen,
                                           color: $0.color) }
        ringThisDevice()
        // Another of the player's devices hosting a room says so in its presence (Burrow 0.7 hands it to the person's own devices).
        ownRoomOffers = known.compactMap { device in
            guard !device.this, case .playing(_, let sent, let room?) = device.presence else { return nil }
            return OpenRoomOffer(link: room, host: device.label, ownDevice: true, version: PresenceGame.decode(sent).version)
        }
        me = mine.map { player($0.person, name: $0.profile?.name ?? "", profile: $0.profile, presence: lastShared ?? OnlinePresence(status: .online)) }
        if speaksForCurrent, let me { adoptIdentity(me) }
        list = FriendList(
            friends: burrow.friends().map { friend in
                var player = self.player(friend.person, name: friend.name, profile: friend.profile, presence: Self.presence(friend.presence))
                Self.apply(notes: friend.notes, to: &player)
                player.muted = friend.muted
                player.lastSeen = friend.lastSeen > 0 ? Date(timeIntervalSince1970: TimeInterval(friend.lastSeen)) : nil
                return player
            },
            requests: burrow.requests().map { player($0.person, name: $0.name, profile: nil, presence: .offline) },
            sent: burrow.sentRequests().map { player($0.person, name: "", profile: nil, presence: .offline) })
        blocked = burrow.blocked().filter(\.blocked).map { player($0.person, name: "", profile: nil, presence: .offline) }
        for profile in [mine?.profile] + burrow.friends().map(\.profile) {
            if let hash = profile?.picture { Task { await keepPicture(hash) } }
        }
    }

    private func player(_ person: String, name: String, profile: Profile?, presence: OnlinePresence) -> OnlinePlayer {
        OnlinePlayer(key: .p2p(person), username: name, name: profile?.name ?? "", friendCode: (try? personFriendCode(id: person)) ?? "",
                     color: AvatarAnimals.background(profile?.fields[Self.colorField]) ?? AvatarAnimals.color(forKey: person), presence: presence,
                     avatar: profile.flatMap { OnlineAvatar($0) })
    }

    private static func presence(_ presence: Presence) -> OnlinePresence {
        switch presence {
        case .online: return OnlinePresence(status: .online)
        case .playing(let titleID, let sent, let room):
            let game = PresenceGame.decode(sent)
            return OnlinePresence(status: .playing, titleID: String(format: "%016llX", titleID), game: game.name, version: game.version, room: room)
        case .offline: return .offline
        }
    }

    fileprivate func handle(_ event: BurrowEvent) {
        switch event {
        case .presence(let person, _, let presence):
            if presence != .offline { resumeDownloads(from: person) }   // a paused file from them goes on
        case .profile(_, let profile):
            if let hash = profile.picture { Task { await keepPicture(hash) } }
        case .synced:
            settingsSynced()
        case .thisDeviceRemoved:
            phase = .removed
        case .room(let event):
            roomEvent(event)
        case .roomOpenedAgain:
            Task { await roomOpenedAgain() }
        case .message(let person, let entry, _):
            chatMessage(from: person, entry)
        case .delivered(let person, let ids):
            chatDelivered(to: person, ids: ids)
        case .groupChanged:
            groupChanged()
        case .history(let person, _):
            chatHistoryChanged(person)
        case .edited(let person, let entry):
            chatEdited(in: person, entry)
        case .retracted(let person, let id):
            chatRetracted(in: person, id: id)
        case .read(let person, let reader, let upTo):
            chatRead(in: person, reader: reader, upTo: upTo)
        default:
            break
        }
        refresh()
    }

    fileprivate func showCode(_ code: String, link: String) {
        linking = Linking(code: code, link: link)
    }

    fileprivate func confirmWords(_ words: [String]) async -> Bool {
        linking = Linking(code: linking?.code ?? "", link: linking?.link ?? "", words: words)
        return await withCheckedContinuation { continuation in
            linkAnswer?.resume(returning: false)
            linkAnswer = continuation
        }
    }

    /// A device's own default name: the Mac's computer name; on iPhone and iPad the model ("iPhone"), since iOS gives an
    /// app the name the owner chose only with an entitlement.
    static var deviceLabel: String {
        #if canImport(AppKit)
        Host.current().localizedName ?? "Mac"
        #elseif canImport(UIKit)
        UIDevice.current.model
        #else
        "Device"
        #endif
    }

    /// The name offered for this device while linking it.
    public static var defaultDeviceName: String { deviceLabel }

    /// Whether this device can rename `device`: any of the player's devices can rename any of them (Burrow 0.10).
    public func canRename(_ device: OnlineDevice) -> Bool { true }

    public enum Seen: Equatable { case now, at(Date), never }

    /// When another device was last seen by this one: connected now (within the last minute), at a time, or never.
    public static func seen(_ device: OnlineDevice, now: Date = Date()) -> Seen {
        guard device.lastSeen > 0 else { return .never }
        let date = Date(timeIntervalSince1970: TimeInterval(device.lastSeen))
        return now.timeIntervalSince(date) < 60 ? .now : .at(date)
    }

    /// The label a keeper gives a device it adds; the device names itself as soon as it runs (nameThisDevice).
    static let placeholderLabel = "Device"
    static let wantedLabelKey = "p2p.wantedLabel"

    /// `base`, or `base 2`, `base 3`... when another device already has it.
    public static func uniqueLabel(_ base: String, taken: [String]) -> String {
        let base = base.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? deviceLabel : base.trimmingCharacters(in: .whitespacesAndNewlines)
        let used = Set(taken.map { $0.lowercased() })
        guard used.contains(base.lowercased()) else { return base }
        var n = 2
        while used.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }

    /// This device names itself in the player's list when it still has the keeper's placeholder (or none): the name chosen
    /// while linking, else its default, numbered if another device has it.
    /// Devices linked before rings get one (`AvatarAnimals.rings(filling:)`): the keeper fills in every device, any other its own.
    private func ringThisDevice() {
        guard let mine = devices.first(where: \.this), let burrow else { return }
        let plan = AvatarAnimals.rings(filling: devices.map { ($0.device, $0.added, $0.color) })
            .filter { (mine.keeper || $0.key == mine.device) && !ringsAsked.contains($0.key) }
        guard !plan.isEmpty else { return }
        ringsAsked.formUnion(plan.keys)
        Task {
            for (device, ring) in plan { _ = try? await burrow.setDeviceColor(device: device, color: ring) }
            self.refresh()
        }
    }

    /// Any of the player's devices can change any device's ring.
    public func setRing(_ device: OnlineDevice, color: String) async {
        guard let burrow = opened("setRing") else { return }
        await work { try await burrow.setDeviceColor(device: device.device, color: color) }
        refresh()
    }

    private func nameThisDevice(_ known: [(device: String, label: String, this: Bool)]) {
        guard let mine = known.first(where: \.this) else { return }
        let wanted = defaults.string(forKey: Self.wantedLabelKey)
        guard mine.label.isEmpty || mine.label == Self.placeholderLabel || wanted != nil else { return }
        let label = Self.uniqueLabel(wanted ?? Self.deviceLabel, taken: known.filter { !$0.this }.map(\.label))
        defaults.removeObject(forKey: Self.wantedLabelKey)
        guard label != mine.label, let burrow else { return }
        Task { _ = try? await burrow.renameDevice(device: mine.device, label: label); self.refresh() }
    }
}

private extension P2PFriends.Phase {
    var failed: Bool { if case .failed = self { true } else { false } }
}

private final class Events: BurrowEvents, @unchecked Sendable {
    weak var owner: P2PFriends?

    init(owner: P2PFriends) { self.owner = owner }

    func event(event: BurrowEvent) {
        let owner = self.owner
        Task { @MainActor in owner?.handle(event) }
    }
}

private final class LinkUi: BurrowLinkUi, @unchecked Sendable {
    weak var owner: P2PFriends?

    init(owner: P2PFriends) { self.owner = owner }

    func showCode(code: String, link: String) {
        let owner = self.owner
        Task { @MainActor in owner?.showCode(code, link: link) }
    }

    func confirmWords(words: [String]) async -> Bool {
        guard let owner = await MainActor.run(body: { self.owner }) else { return false }
        return await owner.confirmWords(words)
    }
}
