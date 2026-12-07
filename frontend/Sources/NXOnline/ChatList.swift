import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct ChatsCard: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    private let open: (String) -> Void
    @EnvironmentObject private var loc: Localizer

    init(friends: OnlineFriends, open: @escaping (String) -> Void) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.open = open
    }

    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

    var body: some View {
        CardGroup(loc.t("friends.chat.chats")) {
            ForEach(Array(p2p.chatList.enumerated()), id: \.element.id) { index, chat in
                if index > 0 { CardDivider() }
                let player = friends.player(person: chat.person)
                let name = player?.displayName ?? loc.t("friends.chat.someone")
                Button { open(chat.person) } label: {
                    HStack(spacing: 0) {
                        Group {
                            if let player {
                                FriendAvatar(player, friends: friends, status: player.presence.status)
                            } else {
                                FriendAvatar(url: nil, name: name, color: AvatarAnimals.color(forKey: chat.person))
                            }
                        }
                        .padding(.leading, DS.Space.m)
                        PlayerRow(name: name, detail: preview(chat)) {
                            if chat.muted {
                                Image(systemName: "bell.slash").font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.Color.textTertiary)
                                    .accessibilityHidden(true)
                            }
                            if let last = chat.last {
                                Text(when(last.sent)).font(DS.Font.footnote).monospacedDigit().foregroundStyle(DS.Color.textTertiary)
                            }
                            CountBadge(count: chat.unread)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityValue(chat.unread > 0 ? String(format: loc.t("friends.chat.unread"), String(chat.unread)) : preview(chat))
                .padTarget("friends.chat." + chat.person, scope: "main") { open(chat.person) }
            }
        }
    }

    private func preview(_ chat: ChatConversation) -> String {
        guard let last = chat.last else { return "" }
        let line = last.text.isEmpty
            ? (last.attachments.isEmpty ? "" : loc.t("friends.chat.pictureMessage"))
            : last.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return last.mine ? String(format: loc.t("friends.chat.you"), line) : line
    }

    private func when(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
            : date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
    }
}

struct CountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 9 ? "9+" : String(count))
                .font(.system(size: 10, weight: .bold)).monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 5).frame(minWidth: 16, minHeight: 16)
                .background(Color.red, in: Capsule())
                .accessibilityLabel(String(count))
        }
    }
}
