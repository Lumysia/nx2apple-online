import OnlineKit
import SwiftUI

struct PlaySheet: View {
    let titleID: String
    let name: String
    var version = ""
    let play: () -> Void
    @ObservedObject private var p2p: P2PFriends = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var chatting = false

    private var inRoom: Bool { p2p.room(for: titleID) != nil }

    var body: some View {
        NavigationStack {
            Form {
                if p2p.phase == .needsSetup && !p2p.offline {
                    PlayerSetupSection(p2p: p2p)
                } else {
                    Section { RoomControls(titleID: titleID, name: name, version: LobbyVersion.usable(version), play: startInRoom, openChat: { chatting = true }) } footer: { RoomFooter(titleID: titleID) }
                    RoomsEntrySection(titleID: titleID, version: LobbyVersion.usable(version), joined: { _ in startInRoom() })
                }
                if !inRoom {
                    Section {
                        Button(action: start) { Label(ShellStrings.text("Play offline"), systemImage: "wifi.slash") }
                            .accessibilityIdentifier("room.playOffline")
                            .shellTarget("onl.play.offline", action: start)
                    }
                }
            }
            .navigationTitle(ShellStrings.text("Play"))
            .navigationDestination(isPresented: $chatting) { RoomChatPage(friends: .shared) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }
                        .shellTarget("onl.play.done", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
        }
        .onlineSheet("onl.play.done", back: { if chatting { chatting = false } else { dismiss() } })
        .presentationDetents([.medium, .large])
        .task { await p2p.open() }
    }

    private func start() {
        dismiss()
        play()
    }

    private func startInRoom() {
        guard let room = p2p.room, room.isFor(titleID) else { return start() }
        dismiss()
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            OnlineLinks.playRoom(room)
        }
    }
}

struct PlayOfflineButton: View {
    let titleID: String
    let name: String
    let play: () -> Void
    var focusPrefix = "lib."
    @ObservedObject private var p2p: P2PFriends = .shared

    var body: some View {
        if p2p.room(for: titleID) == nil {
            Button(action: play) {
                Label(ShellStrings.text("Play offline"), systemImage: "wifi.slash")
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .frame(minHeight: 26)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .accessibilityLabel(ShellStrings.text("Play offline") + ", " + name)
            .accessibilityIdentifier("state.playOffline")
            .shellTarget(focusPrefix + "offline", radius: ShellFocusTarget.capsule, action: play)
        }
    }
}

enum OnlinePlayStart {
    @MainActor static func title(_ game: GameTile, p2p: P2PFriends) -> String {
        guard GameLaunchActions.playsOnline(game.state), let room = p2p.room(for: game.id) else { return game.state.actionTitle }
        return ShellStrings.text("In room · \(String(room.everyone.count))")
    }
}
