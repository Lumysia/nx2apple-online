import Foundation
import BurrowKit
import BurrowModel
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

@MainActor
public final class P2PFriends: Friends {
    public static let shared = P2PFriends()

    @Published public internal(set) var room: OnlineRoom? {
        didSet {
            if room == nil, oldValue != nil, burrow != nil { writeGameFriends() }
            guard let room, room.link == oldValue?.link, room.everyone.filter(\.connected).count != oldValue?.everyone.filter(\.connected).count else { return }
            updateInvites(for: room)
        }
    }
    @Published public internal(set) var roomActivity: RoomActivity = .idle
    @Published public internal(set) var endedRoomTitle: String?
    @Published public internal(set) var awaitingPlayer: String?
    @Published public internal(set) var ownRoomOffers: [OpenRoomOffer] = []
    @Published public internal(set) var lobby: [LobbyListing] = []
    @Published public internal(set) var lobbySearch: LobbySearch = .off
    var bridge: VlanBridge?
    var gameInbox: UInt16 = 0
    var gameMovePatience: Duration = .milliseconds(1500)
    var restartDeclinedFor: String?
    var syncWatch: Task<Void, Never>?
    var syncMessages = 0
    var syncChats: Set<String> = []
    var syncProgressSeen = false
    var syncPatience: Duration = DeviceSync.patience
    var syncQuiet: Duration = DeviceSync.quiet
    @Published public internal(set) var gameToRestartInRoom: String?
    @Published public internal(set) var deviceSync: DeviceSync?
    var roomKeeper: Task<Void, Never>?
    var hostWatch: Task<Void, Never>?
    var linkPoller: Task<Void, Never>?
    var openedRoom: BurrowRoom?
    var roomOpener: any RoomOpener = BurrowRoomOpener()
    var publicEvents: Task<Void, Never>?
    var lobbyBoards: any LobbyBoards = BurrowLobbyBoards()
    var lobbyFeeds: [LobbyFeed] = []
    var lobbyPumps: [Task<Void, Never>] = []
    var lobbyRound = 0
    var lobbyQuery: LobbyQuery?
    var lobbyWaited = false
    var lobbyPatience: Duration = LobbySearch.patience
    var lobbyTickets: [String: BurrowListing] = [:]
    var lastShared: OnlinePresence?
    var lastSharedWithFriends: OnlinePresence?
    #if canImport(UIKit) && !os(macOS)
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    #endif

    public init(folder: URL = AppFolders.data(), defaults: UserDefaults = .standard) {
        super.init(look: AvatarAnimals.look, relays: .shared, folder: folder, defaults: defaults, log: OnlineLog.note)
        watchApp()
    }

    init(showing me: Person?, list: FriendList = FriendList(), phase: Phase = .ready, devices: [OwnDevice] = [], recoveryPhrase: String? = nil,
         blocked: [Person] = [], invite: String = "", linking: Linking? = nil) {
        super.init(look: AvatarAnimals.look, showing: me, list: list, phase: phase, devices: devices, recoveryPhrase: recoveryPhrase,
                   blocked: blocked, invite: invite, linking: linking)
    }

    public override func prepare() {
        guard self === P2PFriends.shared else { return }
        let profiles = OnlineProfiles.shared
        place(folder: profiles.folder(profiles.current), service: profiles.service(profiles.current), offline: !profiles.currentIsOnline)
    }

    public override func closing() async { await switchRoom() }

    public override func cleared() {
        awaitingPlayer = nil
        ownRoomOffers = []
        lastShared = nil
        lastSharedWithFriends = nil
    }

    public override func didOpen() {
        if let burrow { moveMarksToNotes(burrow) }
        Task { await resumeRoom() }
        if let link = awaitingPlayer {
            awaitingPlayer = nil
            notice = nil
            Task { await OnlineLinks.join(link, friends: self) }
        }
    }

    public override func catchUp() {
        keepBridgeAlive()
        super.catchUp()
    }

    public override func handle(_ event: BurrowEvent) {
        switch event {
        case .room(let event): roomEvent(event)
        case .roomOpenedAgain: Task { await resumeRoom() }
        default: break
        }
        super.handle(event)
        deviceSyncHeard(event)
    }

    public override func refresh() {
        super.refresh()
        guard burrow != nil else { return }
        ownRoomOffers = devices.compactMap { device in
            guard !device.this, case .active(_, let room?) = device.presence else { return nil }
            let game = OnlinePresence(device.presence)
            return OpenRoomOffer(link: room, host: device.label, ownDevice: true, version: game.version, compat: device.compat,
                                 game: OnlineLibrary.name(of: game))
        }
        for presence in devices.map(\.presence) + list.friends.map(\.presence) {
            let game = OnlinePresence(presence)
            if game.status == .active { OnlineTitles.learn(game.titleID, ids: game.communicationIDs) }
        }
        let profiles = OnlineProfiles.shared
        guard self === P2PFriends.shared, folder == profiles.folder(profiles.current) else { return }
        profiles.noteCurrentPerson(me?.id)
        if let me { adoptIdentity(me) }
    }

    private func adoptIdentity(_ me: Person) {
        let picture = picture(of: me.avatar).flatMap { try? Data(contentsOf: $0) }
        let preset: String? = if case .preset(let name)? = me.avatar { name } else { nil }
        OnlineProfiles.shared.adoptOnline(name: me.name, picture: picture, animal: picture == nil ? preset : nil, color: ownColor)
    }

    public func share(_ presence: OnlinePresence, friends: OnlinePresence? = nil) async {
        lastShared = presence
        lastSharedWithFriends = friends
        func sent(_ presence: OnlinePresence) -> Presence {
            var shown = presence
            shown.room = room.flatMap { $0.hosting && $0.isFor(presence.titleID) ? $0.link : nil }
            return shown.burrow
        }
        setPresence(sent(presence), friends: friends.map(sent))
    }

    private func watchApp() {
        #if os(macOS)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.leaveRoomForQuit() }
        }
        #elseif canImport(UIKit)
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.holdRoomInBackground() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.releaseBackgroundTime() }
        }
        #endif
    }

    #if canImport(UIKit) && !os(macOS)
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

    static let nicknamesKey = "p2p.nicknames", favoritesKey = "p2p.favorites"

    nonisolated static func notesToMove(nicknames: [String: String], favorites: [String], friends: [String: [String: String]],
                                        fields: Look.Fields) -> [(person: String, key: String, value: String)] {
        var notes: [(person: String, key: String, value: String)] = []
        for (person, nickname) in nicknames.sorted(by: { $0.key < $1.key }) where friends[person].map({ $0[fields.nickname] == nil }) == true {
            notes.append((person, fields.nickname, nickname))
        }
        for person in Set(favorites).sorted() where friends[person].map({ $0[fields.favorite] == nil }) == true {
            notes.append((person, fields.favorite, "1"))
        }
        return notes
    }

    func moveMarksToNotes(_ burrow: Burrow) {
        let nicknames = defaults.dictionary(forKey: Self.nicknamesKey) as? [String: String] ?? [:]
        let favorites = defaults.stringArray(forKey: Self.favoritesKey) ?? []
        guard !nicknames.isEmpty || !favorites.isEmpty else { return }
        let friends = Dictionary(burrow.friends().map { ($0.person, $0.notes) }, uniquingKeysWith: { a, _ in a })
        var moved = true
        for note in Self.notesToMove(nicknames: nicknames, favorites: favorites, friends: friends, fields: look.fields) {
            if (try? burrow.setFriendNote(person: note.person, key: note.key, value: note.value)) == nil { moved = false }
        }
        if moved {
            defaults.removeObject(forKey: Self.nicknamesKey)
            defaults.removeObject(forKey: Self.favoritesKey)
        }
        refresh()
    }
}
