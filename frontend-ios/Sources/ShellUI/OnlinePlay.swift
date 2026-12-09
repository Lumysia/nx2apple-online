import OnlineKit
import SwiftUI

struct PlaySheet: View {
    let titleID: String
    let name: String
    var version = ""
    let play: () -> Void
    @ObservedObject private var p2p: P2PFriends = .shared
    @Environment(\.dismiss) private var dismiss

    private var inRoom: Bool { p2p.room(for: titleID) != nil }

    var body: some View {
        NavigationStack {
            Form {
                if p2p.phase == .needsSetup && !p2p.offline {
                    PlayerSetupSection(p2p: p2p)
                } else {
                    Section { RoomControls(titleID: titleID, name: name, version: LobbyVersion.usable(version), play: startInRoom) } footer: { RoomFooter(titleID: titleID) }
                    if !inRoom { LobbySection(p2p: p2p, titleID: titleID, name: name, version: LobbyVersion.usable(version), play: startInRoom) }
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }
                        .shellTarget("onl.play.done", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
        }
        .onlineSheet("onl.play.done")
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
    @MainActor static func needsSheet(titleID: String) -> Bool { P2PFriends.shared.room(for: titleID) == nil }
}
