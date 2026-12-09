import OnlineKit
import SwiftUI

struct OnlineGame: Identifiable, Hashable {
    let titleID: String
    let name: String

    var id: String { titleID }
}

private struct OnlineGamesKey: EnvironmentKey {
    static let defaultValue: [OnlineGame] = []
}

extension EnvironmentValues {
    var onlineGames: [OnlineGame] {
        get { self[OnlineGamesKey.self] }
        set { self[OnlineGamesKey.self] = newValue }
    }
}

struct PlayTogetherInviteSheet: View {
    let conversation: String
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @Environment(\.onlineGames) private var games
    @Environment(\.dismiss) private var dismiss
    @State private var opening: String?
    @State private var failed = false

    init(conversation: String, friends: OnlineFriends) {
        self.conversation = conversation
        self.friends = friends
        p2p = friends.p2p
    }

    private var openRoom: OnlineRoom? { p2p.room.flatMap { !$0.isPublic && !$0.link.isEmpty ? $0 : nil } }

    var body: some View {
        NavigationStack {
            Form {
                if let room = openRoom {
                    Section {
                        Button { invite(room) } label: {
                            Label(ShellStrings.text("Invite to my room (\(roomName(room)))"), systemImage: "envelope").labelStyle(SettingsRowLabelStyle())
                        }
                        .disabled(opening != nil)
                        .accessibilityIdentifier("together.invite")
                        .shellTarget("onl.together.invite", enabled: opening == nil) { invite(room) }
                    }
                }
                Section {
                    ForEach(games) { game in
                        Button { open(game) } label: {
                            LabeledContent {
                                if opening == game.id { ProgressView() }
                            } label: {
                                Text(ShellStrings.text("Open a room for \(game.name)")).foregroundStyle(.primary).lineLimit(1)
                            }
                        }
                        .disabled(opening != nil)
                        .accessibilityIdentifier("together.game.\(game.id)")
                        .shellTarget("onl.together.game.\(game.id)", enabled: opening == nil) { open(game) }
                    }
                } footer: {
                    if failed {
                        Text(p2p.notice?.text ?? p2p.chatError ?? ShellStrings.text("The invitation could not be sent.")).foregroundStyle(ShellPalette.attention)
                    } else if games.isEmpty {
                        Text(ShellStrings.text("Games in your library show up here."))
                    } else {
                        Text(ShellStrings.text("Everyone in this chat gets a link to join the room."))
                    }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Play together"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Cancel")) { dismiss() }
                        .shellTarget("onl.together.cancel", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
        }
        .onlineSheet("onl.together.cancel")
        .presentationDetents([.medium, .large])
    }

    private func roomName(_ room: OnlineRoom) -> String {
        OnlineLibrary.owned(for: room.titleID)?.name ?? games.first { room.isFor($0.titleID) }?.name ?? room.titleID
    }

    private func open(_ game: OnlineGame) {
        guard opening == nil else { return }
        opening = game.id
        failed = false
        Task {
            if await p2p.hostRoom(titleID: game.titleID, game: game.name), let room = p2p.room, await send(room) {
                dismiss()
            } else {
                failed = true
            }
            opening = nil
        }
    }

    private func invite(_ room: OnlineRoom) {
        guard opening == nil else { return }
        opening = room.titleID
        failed = false
        Task {
            if await send(room) { dismiss() } else { failed = true }
            opening = nil
        }
    }

    private func send(_ room: OnlineRoom) async -> Bool {
        await p2p.send(ShellStrings.text("Come play with me: \(room.link)"), to: conversation)
    }
}
