import Combine
import Foundation
import OnlineKit

@MainActor
public final class ProfileSwitch: ObservableObject {
    enum Page: Equatable { case pick, new, edit(String) }

    public static let shared = ProfileSwitch()

    @Published private(set) var page = Page.pick
    @Published var askNow = false
    @Published var focusRequest: String?
    let profiles: OnlineProfiles
    private var attached = false
    private var newFrom = Page.pick

    init(profiles: OnlineProfiles = .shared) { self.profiles = profiles }

    public func start(settings: ShellSettingsStore, defaultName: String, rename: @escaping (Int, String) -> Bool = { _, _ in false }) {
        guard !attached, NSClassFromString("XCTestCase") == nil, settings.defaults === UserDefaults.standard else { return }
        attached = true
        // One name and one picture per profile: an online profile's are its online player's (OnlineProfiles.adoptOnline).
        profiles.renamePlayer = { [weak settings] id, name in
            guard let settings, let slot = settings.players.first(where: { $0.id == id })?.slot else { return }
            _ = rename(slot, name)
        }
        profiles.sharePicture = { [weak self] _ in await self?.shareCurrentPicture() }
        if let mine = settings.players.first(where: { $0.id == profiles.current }), mine.slot != settings.activePlayerSlot {
            settings.selectPlayer(slot: mine.slot)
        }
        let players = settings.players
        follow(players: players, activeSlot: settings.activePlayerSlot, defaultName: defaultName)
        if profiles.askAtLaunch, players.count > 1 { askNow = true }
    }

    public func follow(players: [ShellPlayerProfile], activeSlot: Int, defaultName: String) {
        guard attached else { return }
        let ids = Set(players.map(\.id))
        let gone = profiles.known.map(\.id).filter { !ids.contains($0) && $0 != OnlineProfiles.defaultID }
        profiles.update(players.map { OnlineProfiles.Known(id: $0.id, slot: $0.slot, name: $0.name.isEmpty ? defaultName : $0.name) })
        let active = (players.first { $0.slot == activeSlot } ?? players.first)?.id ?? OnlineProfiles.defaultID
        let profiles = profiles
        Task {
            for id in gone { await profiles.remove(id) }
            await profiles.switchTo(active)
        }
    }

    var title: String {
        switch page {
        case .pick: ShellStrings.text("Who's playing?")
        case .new: ShellStrings.text("New profile")
        case .edit: ShellStrings.text("Edit profile")
        }
    }

    func name(of profile: ShellPlayerProfile?) -> String { profiles.name(of: profile) }

    func reset() {
        page = .pick
        newFrom = .pick
    }

    func go(_ next: Page) {
        if next == .new { newFrom = page }
        page = next
        focusRequest = focus(for: next)
    }

    @discardableResult
    func back() -> Bool {
        switch page {
        case .pick: return false
        case .new: go(newFrom)
        case .edit: go(.pick)
        }
        return true
    }

    func focus(for page: Page) -> String {
        switch page {
        case .pick: "ply.card." + profiles.current
        case .new, .edit: "ply.name"
        }
    }

    func create(name: String, online: Bool, animal: String, photo: Data?, players: [ShellPlayerProfile], make: (String) -> Bool) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = ShellPlayerValidation.slug(for: trimmed, taken: Set(players.map(\.id)))
        guard make(trimmed) else { return false }
        profiles.add(id, mode: online ? .online : .local, animal: animal, picture: photo)
        return true
    }

    func setPicture(_ id: String, animal: String, photo: Data?) {
        profiles.setAnimal(id, animal)
        profiles.setPicture(id, jpeg: photo)
        guard id == profiles.current, P2PFriends.shared.ready else { profiles.pictureChangedLater(id); return }
        Task { await shareCurrentPicture() }
    }

    func setColor(_ id: String, _ color: String) {
        profiles.setColor(id, color)
        guard id == profiles.current, P2PFriends.shared.ready else { profiles.pictureChangedLater(id); return }
        Task { await P2PFriends.shared.setAvatarColor(color) }
    }

    func setOnline(_ id: String, _ online: Bool) {
        guard profiles.isOnline(id) != online else { return }
        let profiles = profiles
        Task {
            if online { await profiles.goOnline(id) } else { await profiles.goLocal(id) }
        }
    }

    func shareCurrentPicture() async {
        let id = profiles.current
        let p2p = P2PFriends.shared
        guard profiles.isOnline(id), p2p.ready else { return }
        if let url = profiles.picture(id), let data = try? Data(contentsOf: url), let small = AvatarSquare.jpeg(data) {
            _ = await p2p.setPicture(small)
        } else {
            await p2p.setAvatar(animal: profiles.animal(id))
        }
        if let color = profiles.chosenColor(id) { await p2p.setAvatarColor(color) }
    }
}
