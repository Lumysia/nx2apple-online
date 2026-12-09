import OnlineKit
import SwiftUI

struct PlayTogetherInviteSheet: View {
    let conversation: String
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @Environment(\.dismiss) private var dismiss
    @State private var working: PlayTogetherChoice?
    @State private var failed = false

    init(conversation: String, friends: OnlineFriends) {
        self.conversation = conversation
        self.friends = friends
        p2p = friends.p2p
    }

    var body: some View {
        let choices = p2p.playTogetherChoices
        NavigationStack {
            Form {
                Section {
                    ForEach(Array(choices.enumerated()), id: \.offset) { _, choice in
                        Button { take(choice) } label: {
                            LabeledContent {
                                if working == choice { ProgressView() }
                            } label: {
                                Label(title(choice), systemImage: symbol(choice)).labelStyle(SettingsRowLabelStyle()).lineLimit(1)
                            }
                        }
                        .disabled(working != nil)
                        .accessibilityIdentifier("together.\(id(choice))")
                        .shellTarget("onl.together.\(id(choice))", enabled: working == nil) { take(choice) }
                    }
                } footer: {
                    if failed {
                        Text(p2p.notice?.text ?? p2p.chatError ?? ShellStrings.text("The invitation could not be sent.")).foregroundStyle(ShellPalette.attention)
                    } else if choices.isEmpty {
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

    private func title(_ choice: PlayTogetherChoice) -> String {
        switch choice {
        case .invite(let room): ShellStrings.text("Invite to my room (\(OnlineLibrary.owned(for: room.titleID)?.name ?? room.titleID))")
        case .host(let game): ShellStrings.text("Open a room for \(game.name)")
        }
    }

    private func symbol(_ choice: PlayTogetherChoice) -> String {
        switch choice {
        case .invite: "envelope"
        case .host: "gamecontroller"
        }
    }

    private func id(_ choice: PlayTogetherChoice) -> String {
        switch choice {
        case .invite: "invite"
        case .host(let game): "game.\(game.titleID)"
        }
    }

    private func take(_ choice: PlayTogetherChoice) {
        guard working == nil else { return }
        working = choice
        failed = false
        Task {
            if await p2p.playTogether(choice, in: conversation) { dismiss() } else { failed = true }
            working = nil
        }
    }
}
