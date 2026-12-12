import OnlineKit
import SwiftUI

struct PlaySheet: View {
    let titleID: String
    let name: String
    var version = ""
    let play: () -> Void
    @State private var chatting = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlayChoices(titleID: titleID, name: name, version: version, play: play, chatting: $chatting)
        }
        .onlineSheet("onl.play.done", back: { if chatting { chatting = false } else { dismiss() } })
        .presentationDetents([.medium, .large])
    }
}

private struct PlayChoices: View {
    let titleID: String
    let name: String
    let version: String
    let play: () -> Void
    @Binding var chatting: Bool
    @ObservedObject private var p2p: P2PFriends = .shared
    @Environment(\.closeOnlineSheet) private var close

    private var inRoom: Bool { p2p.room(for: titleID) != nil }

    var body: some View {
        Form {
            if p2p.phase == .needsSetup && !p2p.offline {
                PlayerSetupSection(p2p: p2p)
            } else {
                ForEach(PlayPanelPart.allCases, id: \.self) { part in
                    switch part {
                    case .start:
                        Section {
                            RoomControls(titleID: titleID, name: name, version: LobbyVersion.usable(version), play: startInRoom, offline: start,
                                         openChat: { chatting = true })
                        } footer: { RoomFooter(titleID: titleID) }
                    case .rooms:
                        RoomsEntrySection(titleID: titleID, version: LobbyVersion.usable(version), joined: { _ in startInRoom() })
                    case .joinByLink:
                        RoomJoinSection(titleID: titleID, joined: startInRoom)
                    }
                }
            }
            if !inRoom && !RoomControls.offersRooms(p2p, titleID: titleID) {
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
                Button(ShellStrings.text("Done"), action: close)
                    .shellTarget("onl.play.done", radius: ShellFocusTarget.capsule, action: close)
            }
        }
        .task { await p2p.open() }
    }

    private func start() {
        close()
        play()
    }

    private func startInRoom() {
        guard let room = p2p.room, room.isFor(titleID) else { return start() }
        close()
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            OnlineLinks.playRoom(room)
        }
    }
}

enum OnlinePlayStart {
    @MainActor static func title(_ game: GameTile, p2p: P2PFriends) -> String {
        guard GameLaunchActions.playsOnline(game.state), let room = p2p.room(for: game.id) else { return game.state.actionTitle }
        return ShellStrings.text("In room · \(String(room.everyone.count))")
    }
}

extension View {
    func playPanel(_ game: Binding<GameTile?>, start: @escaping (GameTile) -> Void) -> some View {
        sheet(item: game) { game in
            PlaySheet(titleID: game.id, name: game.title, version: game.version, play: { start(game) })
        }
    }
}
