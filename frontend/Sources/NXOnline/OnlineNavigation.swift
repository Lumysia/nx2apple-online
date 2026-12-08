import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

extension Notification.Name {
    package static let openProfilePage = Notification.Name("io.github.lumysia.nx2apple-online.openProfilePage")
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
    @Published var adding = false

    func openChat(with person: String) {
        profile = nil
        chat = person
        NotificationCenter.default.post(name: .openFriendsTab, object: nil)
    }

    func openProfile(_ player: OnlinePlayer) {
        profile = Profile(key: player.key, fallback: player)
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

    package init(profile: Bool) {
        mine = profile
    }

    package var body: some View {
        if mine {
            MyProfilePage()
        } else {
            FriendsPage()
        }
    }
}
