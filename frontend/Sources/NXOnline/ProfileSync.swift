import AppKit
import Combine
import Foundation
import NXCore
import NXLauncher
import NXModel
import OnlineKit

@MainActor
package final class ProfileSync: ObservableObject {
    package enum Page: Equatable { case pick, edit(String), new, confirmRemove(String) }

    package static let shared = ProfileSync()

    @Published package private(set) var players: PlayerProfileStore?
    @Published package private(set) var localizer: Localizer?
    @Published package var switcherOpen = false
    @Published package var page = Page.pick
    package let profiles: OnlineProfiles
    private var watches: Set<AnyCancellable> = []

    package init(profiles: OnlineProfiles = .shared) { self.profiles = profiles }

    package func attach(_ players: PlayerProfileStore, localizer: Localizer) {
        guard self.players == nil else { return }
        self.players = players
        self.localizer = localizer
        // One name and one picture per profile: an online profile's are its online player's (OnlineProfiles.adoptOnline).
        profiles.renamePlayer = { [weak self, weak players] id, name in
            guard let players, players.profiles.contains(where: { $0.id == id }) else { return }
            players.rename(id, to: name)
            self?.report(players.profiles)   // the store's sink sees the list before it changes
        }
        profiles.sharePicture = { [weak self] _ in await self?.shareCurrentPicture() }
        if players.profiles.contains(where: { $0.id == profiles.current }) {
            players.select(profiles.current)
        } else {
            follow(players.activeID)
        }
        report(players.profiles)
        players.$profiles.dropFirst().sink { [weak self] list in
            MainActor.assumeIsolated { self?.changed(list) }
        }.store(in: &watches)
        players.$activeID.dropFirst().removeDuplicates().sink { [weak self] id in
            MainActor.assumeIsolated { self?.follow(id) }
        }.store(in: &watches)
        localizer.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { if let self, let list = self.players?.profiles { self.report(list) } } }
        }.store(in: &watches)
        if profiles.askAtLaunch, players.profiles.count > 1 { openSwitcher() }
    }

    private func changed(_ list: [PlayerProfile]) {
        let ids = Set(list.map(\.id))
        let gone = profiles.known.map(\.id).filter { !ids.contains($0) && $0 != OnlineProfiles.defaultID }
        report(list)
        for id in gone { Task { await profiles.remove(id) } }
    }

    private func report(_ list: [PlayerProfile]) {
        guard let players else { return }
        profiles.update(list.map { OnlineProfiles.Known(id: $0.id, slot: $0.effectiveSlot, name: players.displayName($0)) })
    }

    private func follow(_ id: String) {
        Task { await profiles.switchTo(id) }
    }

    // MARK: The switcher

    package func openSwitcher() {
        page = .pick
        switcherOpen = true
    }

    package func openEditor() {
        page = .edit(profiles.current)
        switcherOpen = true
    }

    package func back() {
        guard switcherOpen else { return }
        switch page {
        case .pick, .edit: switcherOpen = false
        case .new, .confirmRemove: page = .pick
        }
    }

    // MARK: Changes, upstream's store first

    package func select(_ id: String) {
        players?.select(id)
        switcherOpen = false
    }

    @discardableResult
    package func create(name: String, online: Bool, animal: String, photo: Data?) -> Bool {
        guard let players, let profile = players.create(name: name) else { return false }
        profiles.add(profile.id, mode: online ? .online : .local, animal: animal, picture: photo)
        return true
    }

    package func rename(_ id: String, to name: String) {
        guard let players, let profile = players.profiles.first(where: { $0.id == id }),
              players.displayName(profile) != name.trimmingCharacters(in: .whitespacesAndNewlines) else { return }
        players.rename(id, to: name)
        profiles.renamed(id, to: name)
    }

    package func setPicture(_ id: String, animal: String, photo: Data?) {
        profiles.setAnimal(id, animal)
        profiles.setPicture(id, jpeg: photo)
        guard id == profiles.current, P2PFriends.shared.ready else { profiles.pictureChangedLater(id); return }
        Task { await shareCurrentPicture() }
    }

    package func setColor(_ id: String, _ color: String) {
        profiles.setColor(id, color)
        guard id == profiles.current, P2PFriends.shared.ready else { profiles.pictureChangedLater(id); return }
        Task { await P2PFriends.shared.setAvatarColor(color) }
    }

    package func shareCurrentPicture() async {
        let id = profiles.current
        let p2p = P2PFriends.shared
        guard profiles.isOnline(id), p2p.ready else { return }
        if let color = profiles.chosenColor(id) { await p2p.setAvatarColor(color) }
        if let url = profiles.picture(id), let image = NSImage(contentsOf: url), let small = AvatarPicture.square(image) {
            _ = await p2p.setPicture(small)
        } else {
            await p2p.setAvatar(animal: profiles.animal(id))
        }
    }

    package func setOnline(_ id: String, _ online: Bool) {
        guard profiles.isOnline(id) != online else { return }
        Task {
            if online { await profiles.goOnline(id) } else { await profiles.goLocal(id) }
        }
    }

    package func remove(_ id: String) {
        page = .pick
        players?.remove(id)
    }
}
