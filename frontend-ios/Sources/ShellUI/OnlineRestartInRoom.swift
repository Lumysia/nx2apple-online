import OnlineKit
import SwiftUI

struct RestartInRoomSheet: View {
    @ObservedObject var p2p: P2PFriends
    let close: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Text(ShellStrings.text("Save in the game, then restart it in the room?"))
                Section {
                    Button(ShellStrings.text("Restart"), action: restart)
                        .accessibilityIdentifier("room.restart")
                        .shellTarget("onl.restart.now", action: restart)
                    Button(ShellStrings.text("Later"), action: later)
                        .accessibilityIdentifier("room.restartLater")
                        .shellTarget("onl.restart.later", action: later)
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("This game was started offline"))
        }
        .onlineSheet("onl.restart.later", back: later)
        .presentationDetents([.medium])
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

private struct RestartInRoomPrompt: ViewModifier {
    @ObservedObject var p2p: P2PFriends
    @State private var asking = false

    func body(content: Content) -> some View {
        content
            .onChange(of: p2p.gameToRestartInRoom != nil, initial: true) { _, ask in asking = ask }
            .sheet(isPresented: $asking, onDismiss: { p2p.restartLater() }) {
                RestartInRoomSheet(p2p: p2p) { asking = false }
            }
    }
}

extension View {
    func asksToRestartInRoom(_ p2p: P2PFriends) -> some View {
        modifier(RestartInRoomPrompt(p2p: p2p))
    }
}
