import NextendoKit
import SwiftUI

struct OnlineChatsView: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String?

    init(friends: OnlineFriends = .shared, person: String? = nil) {
        self.friends = friends
        p2p = friends.p2p
        _selection = State(initialValue: person)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(p2p.chatList) { chat in
                    ChatRow(chat: chat, friends: friends).tag(chat.person)
                }
            }
            .overlay {
                if p2p.chatList.isEmpty {
                    ContentUnavailableView {
                        Label(ShellStrings.text("No chats yet"), systemImage: "bubble.left.and.bubble.right")
                    } description: {
                        Text(p2p.offline ? ShellStrings.text("This profile plays offline.")
                                         : ShellStrings.text("Open a friend in Friends and send them a message."))
                    }
                }
            }
            .navigationTitle(ShellStrings.text("Chats"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }.accessibilityIdentifier("chats.done")
                }
            }
        } detail: {
            if let selection {
                NavigationStack { NextendoChatView(person: selection, friends: friends) }
                    .id(selection)
            } else {
                ContentUnavailableView(ShellStrings.text("Choose a chat"), systemImage: "bubble.left")
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(ShellPalette.cream)
        .preferredColorScheme(.dark)
        .presentationSizing(.page)
        .task {
            await p2p.open()
            await p2p.loadConversations()
        }
    }
}

struct ChatRow: View {
    let chat: ChatConversation
    @ObservedObject var friends: OnlineFriends

    var body: some View {
        let player = friends.player(person: chat.person)
        let name = player?.displayName ?? ShellStrings.text("Someone")
        HStack(spacing: 12) {
            FriendPicture(player: player, friends: friends, size: 40, status: player?.presence.status)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(chat.unread > 0 ? .body.weight(.semibold) : .body).lineLimit(1)
                    if chat.muted { Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(.secondary) }
                }
                Text(Self.preview(chat)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if let last = chat.last {
                    Text(Self.when(last.sent)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                ChatCountBadge(count: chat.unread)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(name)
        .accessibilityValue(chat.unread > 0 ? ShellStrings.text("\(String(chat.unread)) unread") : Self.preview(chat))
        .accessibilityIdentifier("chats.chat.\(chat.person)")
    }

    static func preview(_ chat: ChatConversation) -> String {
        guard let last = chat.last else { return "" }
        let line: String
        if !last.text.isEmpty {
            line = last.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        } else if let first = last.attachments.first {
            line = first.isImage ? ShellStrings.text("Photo") : first.isVideo ? ShellStrings.text("Video clip")
                : first.isAudio ? ShellStrings.text("Audio file") : (first.name.isEmpty ? ShellStrings.text("File") : first.name)
        } else {
            line = ""
        }
        return last.mine ? ShellStrings.text("You: \(line)") : line
    }

    static func when(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(date: .abbreviated, time: .omitted)
    }
}

struct ChatsToolbarLabel: View {
    @ObservedObject private var p2p = P2PFriends.shared

    var body: some View {
        let count = p2p.unreadMessages
        Label(ShellStrings.text("Chats"), systemImage: "bubble.left.and.bubble.right")
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Text(count > 9 ? "9+" : String(count))
                        .font(.caption2.bold()).monospacedDigit().foregroundStyle(.white)
                        .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                        .background(Color.red, in: Capsule())
                        .offset(x: 8, y: -6)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityValue(count > 0 ? ShellStrings.text("\(String(count)) unread") : "")
    }
}
