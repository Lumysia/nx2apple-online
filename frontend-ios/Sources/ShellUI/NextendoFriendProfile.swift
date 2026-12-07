import NextendoKit
import SwiftUI

struct FriendProfileView: View {
    let friend: OnlinePlayer
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    var messages = true
    @Environment(\.dismiss) private var dismiss
    @State private var asking: NextendoFriendAction?
    @State private var nickname = ""
    @State private var invited = false
    @FocusState private var naming: Bool

    init(friend: OnlinePlayer, friends: OnlineFriends = .shared, messages: Bool = true) {
        self.friend = friend
        self.friends = friends
        p2p = friends.p2p
        self.messages = messages
    }

    private var current: OnlinePlayer {
        (friends.list.friends + friends.list.requests + friends.list.sent + friends.blocked).first { $0.key == friend.key } ?? friend
    }
    private var isFriend: Bool { friends.list.friends.contains { $0.key == friend.key } }
    private var canInvite: Bool {
        guard isFriend, current.key.p2p != nil, let room = p2p.room, !room.isPublic, !room.link.isEmpty else { return false }
        return !room.members.contains { $0.person == current.key.p2p }
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    FriendPicture(player: current, friends: friends, size: 104, status: current.presence.status)
                    Text(current.displayName).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    if !current.nickname.isEmpty {
                        Text(ShellStrings.text("Goes by \(current.ownName)")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(current.presence.text).font(.subheadline).foregroundStyle(current.presence.status == .offline ? Color.secondary : ShellPalette.ready)
                    if !current.friendCode.isEmpty {
                        Text(verbatim: "\(ShellStrings.text("Friend code")) \(current.friendCode)")
                            .font(.footnote).monospacedDigit().foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    if let room = current.presence.room, p2p.room?.link != room {
                        Button { Task { await OnlineLinks.join(room, friends: p2p) } } label: {
                            Label(ShellStrings.text("Join"), systemImage: "shareplay").padding(.horizontal, 8)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(ShellPalette.cream)
                        .foregroundStyle(.black)
                        .padding(.top, 4)
                        .accessibilityIdentifier("profile.join")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            if isFriend, current.key.p2p != nil {
                Section {
                    TextField(current.ownName, text: $nickname)
                        .focused($naming)
                        .submitLabel(.done)
                        .onSubmit(saveNickname)
                        .accessibilityIdentifier("profile.nickname")
                } header: {
                    Text(ShellStrings.text("The name you call them"))
                } footer: {
                    Text(ShellStrings.text("Only you see this name. Leave it empty to use theirs."))
                }
            }

            if isFriend {
                Section {
                    if messages, let person = current.key.p2p {
                        NavigationLink {
                            NextendoChatView(person: person, friends: friends)
                        } label: {
                            Label(ShellStrings.text("Message"), systemImage: "bubble.left")
                        }
                        .accessibilityIdentifier("profile.message")
                    }
                    if canInvite {
                        Button(action: invite) {
                            Label(invited ? ShellStrings.text("Invitation sent") : ShellStrings.text("Invite to my room"),
                                  systemImage: invited ? "checkmark" : "envelope")
                        }
                        .disabled(invited)
                        .accessibilityIdentifier("profile.invite")
                    }
                    if let since = current.since {
                        LabeledContent(ShellStrings.text("Friends since"), value: since.formatted(date: .long, time: .omitted))
                    }
                }
            }

            if current.key.nextendo != nil {
                Section(ShellStrings.text("Play history")) {
                    let history = friends.histories[current.key] ?? []
                    if history.isEmpty { Text(ShellStrings.text("No games played yet")).foregroundStyle(.secondary) }
                    ForEach(history) { PlayedLine(game: $0) }
                }
            }

            if isFriend {
                Section {
                    Button(current.favorite ? ShellStrings.text("Remove from favourites") : ShellStrings.text("Add to favourites")) {
                        Task { await friends.setFavorite(!current.favorite, for: current) }
                    }
                    if current.key.p2p != nil {
                        Button(current.muted ? ShellStrings.text("Unmute") : ShellStrings.text("Mute")) {
                            Task { await p2p.setMuted(!current.muted, for: current) }
                        }
                        .accessibilityIdentifier("friends.mute")
                    }
                    Button(ShellStrings.text("Block"), role: .destructive) { asking = .block }
                    Button(ShellStrings.text("Remove friend"), role: .destructive) { asking = .remove }
                }
            }
        }
        .navigationTitle(current.displayName)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            nickname = current.nickname
            if current.key.nextendo != nil { await friends.loadHistory(of: current) }
        }
        .onChange(of: naming) { _, focused in if !focused { saveNickname() } }
        .onDisappear(perform: saveNickname)
        .confirmationDialog(question, isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }), titleVisibility: .visible) {
            if let action = asking {
                Button(action == .block ? ShellStrings.text("Block") : ShellStrings.text("Remove friend"), role: .destructive) {
                    Task {
                        await friends.perform(action, on: current)
                        dismiss()
                    }
                }
            }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        }
    }

    private var question: String {
        let name = current.displayName
        return asking == .block ? ShellStrings.text("Block \(name)? They leave your friends and cannot send you requests.")
                                : ShellStrings.text("Remove \(name) from your friends?")
    }

    private func saveNickname() {
        guard isFriend, current.key.p2p != nil, nickname.trimmingCharacters(in: .whitespacesAndNewlines) != current.nickname else { return }
        p2p.setNickname(nickname, for: current)
    }

    private func invite() {
        guard let room = p2p.room, let person = current.key.p2p else { return }
        let text = ShellStrings.text("Come play with me: \(room.link)")
        Task { invited = await p2p.send(text, to: person) }
    }
}
