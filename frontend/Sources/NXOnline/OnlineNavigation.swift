import SwiftUI
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

extension Notification.Name {
    package static let openProfilePage = Notification.Name("io.github.lumysia.nx2apple-online.openProfilePage")
}

package struct OnlineGame: Equatable, Hashable {
    package var titleID: String
    package var name: String

    package init(titleID: String, name: String) {
        self.titleID = titleID
        self.name = name
    }
}

@MainActor
package final class OnlineNavigation: ObservableObject {
    package struct Profile: Equatable {
        var person: String
        var fallback: Person?
    }

    package static let shared = OnlineNavigation()

    @Published var chat: String?
    @Published var profile: Profile?
    @Published var adding = false
    @Published var groupPage: String?
    @Published var creatingGroup = false
    @Published var settings = false

    package func openSettings() {
        profile = nil
        groupPage = nil
        adding = false
        settings = true
        NotificationCenter.default.post(name: .openFriendsTab, object: nil)
    }

    func openChat(with person: String) {
        settings = false
        profile = nil
        groupPage = nil
        adding = false
        chat = person
        NotificationCenter.default.post(name: .openFriendsTab, object: nil)
    }

    func openProfile(_ player: Person) {
        settings = false
        groupPage = nil
        profile = Profile(person: player.id, fallback: player)
        NotificationCenter.default.post(name: .openFriendsTab, object: nil)
    }

    func closeProfile() {
        profile = nil
    }

    package static func openMyProfile() {
        NotificationCenter.default.post(name: .openProfilePage, object: nil)
    }
}

package struct OnlinePage: View {
    private let mine: Bool
    private let games: [OnlineGame]

    package init(profile: Bool, games: [OnlineGame]) {
        mine = profile
        self.games = games
    }

    package var body: some View {
        if mine {
            MyProfilePage()
        } else {
            FriendsPage(games: games).modifier(DeviceSyncPresenter(p2p: .shared))
        }
    }
}
