import OnlineKit
import SwiftUI

struct RestartInRoomSheet: View {
    @ObservedObject var p2p: P2PFriends

    var body: some View {
        NavigationStack {
            Form {
                Text(ShellStrings.text("Save in the game, then restart it in the room?"))
                RestartInRoomChoices(p2p: p2p)
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("This game was started offline"))
        }
        .onlineSheet("onl.restart.later", back: { p2p.restartLater() })
        .presentationDetents([.medium])
    }
}

private struct RestartInRoomChoices: View {
    @ObservedObject var p2p: P2PFriends
    @Environment(\.closeOnlineSheet) private var close

    var body: some View {
        Section {
            Button(ShellStrings.text("Restart"), action: restart)
                .accessibilityIdentifier("room.restart")
                .shellTarget("onl.restart.now", action: restart)
            Button(ShellStrings.text("Later"), action: later)
                .accessibilityIdentifier("room.restartLater")
                .shellTarget("onl.restart.later", action: later)
        }
    }

    private func restart() {
        p2p.restartGameInRoom()
        close()
    }

    private func later() {
        p2p.restartLater()
        close()
    }
}

extension View {
    func asksToRestartInRoom(_ p2p: P2PFriends) -> some View {
        sheet(isPresented: Binding(get: { p2p.gameToRestartInRoom != nil }, set: { if !$0 { p2p.restartLater() } })) {
            RestartInRoomSheet(p2p: p2p)
        }
    }
}
