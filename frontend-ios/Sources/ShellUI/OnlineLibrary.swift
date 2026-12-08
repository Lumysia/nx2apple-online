import OnlineKit
import SwiftUI

extension LibraryView {
    var onlineGames: [OnlineGame] { games.map { OnlineGame(titleID: $0.game.id, name: $0.game.title) } }

    var onlineOpen: Bool { friendsOpen || profileOpen || onlineFocus.isOpen }

    var onlineFocusLink: OnlineFocusLink { OnlineFocusLink(scopes: onlineFocus, handle: { handle($0, from: .keyboard) }) }

    func onlineBack() {
        if onlineFocus.back() { return }
        friendsOpen = false
        profileOpen = false
    }

    var profileSheet: some View {
        OnlineMyProfileView(
            players: players,
            activeSlot: activePlayerSlot,
            onSelect: { guardedActions.onSelectPlayer($0) },
            onManage: {
                pendingMenuAction = {
                    openPlayers()
                    profileSwitch.go(.manage)
                }
                profileOpen = false
            })
    }
}
