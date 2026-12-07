import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

extension Notification.Name {
    package static let openChatsTab = Notification.Name("io.github.lumysia.nx2apple-online.openChatsTab")
}

@MainActor
package final class OnlineNavigation: ObservableObject {
    package struct Profile: Equatable {
        var key: PlayerKey
        var fallback: OnlinePlayer?
    }

    package static let shared = OnlineNavigation()

    @Published var chat: String?
    @Published var profile: Profile?

    func openChat(with person: String) {
        chat = person
        NotificationCenter.default.post(name: .openChatsTab, object: nil)
    }

    func openProfile(_ player: OnlinePlayer) {
        profile = Profile(key: player.key, fallback: player)
        NotificationCenter.default.post(name: .openFriendsTab, object: nil)
    }

    func closeProfile() {
        profile = nil
    }
}

package struct OnlinePage: View {
    private let chats: Bool
    private let games: [OnlineGame]

    package init(chats: Bool, games: [OnlineGame]) {
        self.chats = chats
        self.games = games
    }

    package var body: some View {
        if chats {
            ChatsPage()
        } else {
            FriendsPage(games: games)
        }
    }
}
