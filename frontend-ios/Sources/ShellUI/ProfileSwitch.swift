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
        AvatarAnimals.word = { ShellStrings.setting($0) }
        AvatarAnimals.namePattern = { ShellStrings.setting("%1$@ %2$@") }
        guard !attached, NSClassFromString("XCTestCase") == nil, Self.follows(settings) else { return }
        attached = true
        profiles.renamePlayer = { [weak settings] id, name in
            guard let settings, let slot = settings.players.first(where: { $0.id == id })?.slot else { return }
            _ = rename(slot, name)
        }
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
        profiles.update(Self.known(players, defaultName: defaultName))
        let active = (players.first { $0.slot == activeSlot } ?? players.first)?.id ?? OnlineProfiles.defaultID
        let profiles = profiles
        Task {
            for id in gone { await profiles.remove(id) }
            await profiles.switchTo(active)
        }
    }

    static func follows(_ settings: ShellSettingsStore) -> Bool { settings === ShellSettingsStore.current }

    static func known(_ players: [ShellPlayerProfile], defaultName: String) -> [OnlineProfiles.Known] {
        players.map { OnlineProfiles.Known(id: $0.id, slot: $0.slot, name: $0.name.isEmpty ? defaultName : $0.name) }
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

}
