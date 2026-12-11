import BurrowModel
import OnlineKit
import SwiftUI

struct FriendProfileView: View {
    let friend: Person
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    var messages = true
    @Environment(\.dismiss) private var dismiss
    @State private var asking: FriendAction?
    @State private var nickname = ""
    @State private var playingTogether = false
    @State private var chatting = false
    @FocusState private var naming: Bool

    init(friend: Person, friends: OnlineFriends = .shared, messages: Bool = true) {
        self.friend = friend
        self.friends = friends
        p2p = friends.p2p
        self.messages = messages
    }

    private var current: Person {
        (friends.list.friends + friends.list.requests + friends.list.sent + friends.blocked).first { $0.id == friend.id } ?? friend
    }
    private var isFriend: Bool { friends.list.friends.contains { $0.id == friend.id } }
    private var canPlayTogether: Bool {
        isFriend && !p2p.playTogetherChoices.isEmpty && !(p2p.room?.members.contains { $0.person == current.id } ?? false)
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    FriendPicture(player: current, friends: friends, size: 104, status: current.status)
                    Text(current.displayName).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                    if !current.nickname.isEmpty {
                        Text(ShellStrings.text("Goes by \(current.ownName)")).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(current.statusText).font(.subheadline).foregroundStyle(current.status.textColor)
                    if !current.friendCode.isEmpty {
                        Text(verbatim: "\(ShellStrings.text("Friend code")) \(current.friendCode)")
                            .font(.footnote).monospacedDigit().foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }

            if isFriend {
                if messages || hasPeerActions {
                    Section {
                        ForEach(FriendPageAction.allCases.filter { $0 == .message }, id: \.self) { action($0) }
                        if hasPeerActions {
                            ViewThatFits(in: .horizontal) {
                                EqualRow(spacing: 12) { peerActions }
                                VStack(spacing: 10) { peerActions }
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField(current.ownName, text: $nickname)
                        .focused($naming)
                        .submitLabel(.done)
                        .onSubmit(saveNickname)
                        .accessibilityIdentifier("profile.nickname")
                    if let since = current.since {
                        LabeledContent(ShellStrings.text("Friends since"), value: since.formatted(date: .long, time: .omitted))
                    }
                } header: {
                    Text(ShellStrings.text("The name you call them"))
                } footer: {
                    Text(ShellStrings.text("Only you see this name. Leave it empty to use theirs."))
                }
                Section {
                    ForEach(FriendManageAction.allCases.filter { !$0.destructive }, id: \.self) { manage($0) }
                }
                Section {
                    DestructiveRowButtons(items: FriendManageAction.allCases.filter(\.destructive).map(destructiveItem))
                }
            } else if let room = p2p.joinableRoom(of: current) {
                Section { joinButton(room) }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
        .onlineForm()
        .onlineTitle(current.displayName)
        .task {
            nickname = current.nickname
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

    private var hasPeerActions: Bool { canPlayTogether || p2p.joinableRoom(of: current) != nil }

    private var peerActions: some View {
        ForEach(FriendPageAction.allCases.filter { $0 != .message }, id: \.self) { action($0) }
    }

    @ViewBuilder private func action(_ action: FriendPageAction) -> some View {
        switch action {
        case .message:
            if messages {
                Button { chatting = true } label: {
                    Label(ShellStrings.text("Message"), systemImage: "bubble.left.fill").frame(maxWidth: .infinity, minHeight: 26)
                }
                .onlinePrimaryButton()
                .controlSize(.large)
                .accessibilityIdentifier("profile.message")
                .shellTarget("onl.profile.message", radius: ShellFocusTarget.capsule) { chatting = true }
                .navigationDestination(isPresented: $chatting) { OnlineChatView(conversation: current.id, friends: friends) }
            }
        case .join:
            if let room = p2p.joinableRoom(of: current) { joinButton(room) }
        case .playTogether:
            if canPlayTogether {
                Button { playingTogether = true } label: {
                    Label(ShellStrings.text("Play together"), systemImage: "gamecontroller").frame(maxWidth: .infinity, minHeight: 26)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("profile.together")
                .shellTarget("onl.profile.together", radius: ShellFocusTarget.capsule) { playingTogether = true }
                .sheet(isPresented: $playingTogether) { PlayTogetherInviteSheet(conversation: current.id, friends: friends) }
            }
        }
    }

    private func joinButton(_ room: String) -> some View {
        Button { join(room) } label: {
            Label(ShellStrings.text("Join"), systemImage: "shareplay").frame(maxWidth: .infinity, minHeight: 26)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(p2p.roomBusy)
        .accessibilityIdentifier("profile.join")
        .shellTarget("onl.profile.join", enabled: !p2p.roomBusy, radius: ShellFocusTarget.capsule) { join(room) }
    }

    private func join(_ room: String) { Task { await OnlineLinks.join(room, friends: p2p) } }

    @ViewBuilder private func manage(_ action: FriendManageAction) -> some View {
        switch action {
        case .favorite:
            Button(action: toggleFavorite) {
                Label(current.favorite ? ShellStrings.text("Remove from favourites") : ShellStrings.text("Add to favourites"),
                      systemImage: current.favorite ? "star.slash" : "star")
                    .labelStyle(SettingsRowLabelStyle())
            }
            .accessibilityIdentifier("profile.favorite")
            .shellTarget("onl.profile.favorite", action: toggleFavorite)
        case .mute:
            Button(action: toggleMute) {
                Label(current.muted ? ShellStrings.text("Unmute") : ShellStrings.text("Mute"), systemImage: current.muted ? "bell" : "bell.slash")
                    .labelStyle(SettingsRowLabelStyle())
            }
            .accessibilityIdentifier("friends.mute")
            .shellTarget("onl.friends.mute", action: toggleMute)
        case .block, .remove:
            EmptyView()
        }
    }

    private func destructiveItem(_ action: FriendManageAction) -> DestructiveRowButtons.Item {
        action == .block
            ? .init(title: ShellStrings.text("Block"), symbol: "nosign", id: "profile.block") { asking = .block }
            : .init(title: ShellStrings.text("Remove friend"), symbol: "person.badge.minus", id: "profile.remove") { asking = .remove }
    }

    private func toggleFavorite() { Task { await friends.setFavorite(!current.favorite, for: current) } }

    private func toggleMute() { Task { await p2p.setMuted(!current.muted, for: current) } }

    private func saveNickname() {
        guard isFriend, nickname.trimmingCharacters(in: .whitespacesAndNewlines) != current.nickname else { return }
        p2p.setNickname(nickname, for: current)
    }
}
