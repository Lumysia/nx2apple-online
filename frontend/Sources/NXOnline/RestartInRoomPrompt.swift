import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

/// Asks once when a room opens or is joined while its game, started offline, still runs: restart it in the room or later.
struct RestartInRoomPrompt: ViewModifier {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer

    func body(content: Content) -> some View {
        content.alert(loc.t("online.rooms.restartTitle"), isPresented: asking) {
            Button(loc.t("online.rooms.restart")) { p2p.restartGameInRoom() }
            Button(loc.t("online.rooms.later"), role: .cancel) { p2p.restartLater() }
        } message: {
            Text(loc.t("online.rooms.restartNote"))
        }
    }

    private var asking: Binding<Bool> {
        Binding(get: { p2p.gameToRestartInRoom != nil }, set: { _ in })
    }
}

package extension View {
    @MainActor func restartInRoomPrompt(_ p2p: P2PFriends = .shared) -> some View {
        modifier(RestartInRoomPrompt(p2p: p2p))
    }
}
