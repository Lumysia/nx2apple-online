import OnlineKit
import SwiftUI

struct RestartInRoomSheet: View {
    @ObservedObject var p2p: P2PFriends

    var body: some View {
        NavigationStack {
            Form {
                Text(ShellStrings.text("Save in the game, then restart it in the room?"))
                Section {
                    Button(ShellStrings.text("Restart")) { p2p.restartGameInRoom() }
                        .accessibilityIdentifier("room.restart")
                        .shellTarget("onl.restart.now") { p2p.restartGameInRoom() }
                    Button(ShellStrings.text("Later")) { p2p.restartLater() }
                        .accessibilityIdentifier("room.restartLater")
                        .shellTarget("onl.restart.later") { p2p.restartLater() }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("This game was started offline"))
        }
        .onlineSheet("onl.restart.later", back: { p2p.restartLater() })
        .presentationDetents([.medium])
    }
}

extension View {
    func asksToRestartInRoom(_ p2p: P2PFriends) -> some View {
        sheet(isPresented: Binding(get: { p2p.gameToRestartInRoom != nil }, set: { if !$0 { p2p.restartLater() } })) {
            RestartInRoomSheet(p2p: p2p)
        }
    }
}
