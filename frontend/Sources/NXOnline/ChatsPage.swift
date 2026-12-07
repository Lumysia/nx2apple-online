import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

extension OnlineFriends {
    func player(person: String) -> OnlinePlayer? {
        (list.friends + list.requests + list.sent + blocked).first { $0.key.p2p == person }
    }
}

struct ChatsPage: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var navigation: OnlineNavigation
    @EnvironmentObject private var loc: Localizer
    @State private var search = ""

    static let listWidth: CGFloat = 300

    init(friends: OnlineFriends = .shared, navigation: OnlineNavigation = .shared) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        _navigation = ObservedObject(wrappedValue: navigation)
    }

    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: Self.listWidth)
            Rectangle().fill(DS.Color.separator).frame(width: 1)
            Group {
                if let person = navigation.chat, p2p.ready {
                    ChatConversation(friends: friends, person: person).id(person)
                } else {
                    placeholder
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(DS.Color.background)
        .task { await p2p.open() }
    }

    private var placeholder: some View {
        VStack(spacing: DS.Space.s) {
            Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 40, weight: .light)).foregroundStyle(DS.Color.textTertiary)
            Text(loc.t(p2p.ready ? "friends.chat.pick" : "friends.chat.noPlayer")).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
                .multilineTextAlignment(.center)
            if !p2p.ready {
                Button(loc.t("friends.openTab")) { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("chats.friends", scope: "main") { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
            }
        }
        .padding(DS.Space.xl)
    }

    // MARK: The list

    private var conversations: [ChatConversation] {
        let words = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return p2p.chatList }
        return p2p.chatList.filter { chat in
            name(of: chat.person).localizedCaseInsensitiveContains(words) || (chat.last?.text.localizedCaseInsensitiveContains(words) ?? false)
        }
    }

    private var startable: [OnlinePlayer] {
        friends.list.friends.filter { $0.key.p2p != nil }.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    private func name(of person: String) -> String {
        friends.player(person: person)?.displayName ?? loc.t("friends.chat.someone")
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Space.xs) {
                HStack(spacing: DS.Space.xs) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(DS.Color.textTertiary)
                    TextField(loc.t("friends.chat.search"), text: $search)
                        .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                        .accessibilityLabel(loc.t("friends.chat.search"))
                    if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.Color.textTertiary) }
                            .buttonStyle(.plain).accessibilityLabel(loc.t("library.clearSearch"))
                    }
                }
                .padding(.horizontal, DS.Space.s).frame(height: LauncherControl.height)
                .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
                .padTarget("chats.search", scope: "main", radius: DS.Radius.chip)
                Menu {
                    ForEach(startable, id: \.key) { friend in
                        Button(friend.displayName) { if let person = friend.key.p2p { navigation.openChat(with: person) } }
                    }
                } label: {
                    Image(systemName: "square.and.pencil").font(.system(size: 15, weight: .medium))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(startable.isEmpty)
                .help(loc.t("friends.chat.new")).accessibilityLabel(loc.t("friends.chat.new"))
            }
            .padding(DS.Space.s)
            Rectangle().fill(DS.Color.separator).frame(height: 1)
            if p2p.chatList.isEmpty {
                VStack(spacing: DS.Space.s) {
                    Text(loc.t("friends.chat.none")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                .padding(DS.Space.l)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(conversations) { chat in row(chat) }
                        if conversations.isEmpty {
                            Text(loc.t("friends.chat.noMatch")).font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary)
                                .padding(DS.Space.l)
                        }
                    }
                    .padding(.vertical, DS.Space.xs)
                }
            }
        }
        .background(DS.Color.surface)
    }

    private func row(_ chat: ChatConversation) -> some View {
        let player = friends.player(person: chat.person)
        let name = player?.displayName ?? loc.t("friends.chat.someone")
        let selected = navigation.chat == chat.person
        return Button { navigation.chat = chat.person } label: {
            HStack(spacing: DS.Space.s) {
                if let player {
                    FriendAvatar(player, friends: friends, status: player.presence.status, size: 40)
                } else {
                    FriendAvatar(url: nil, name: name, color: AvatarAnimals.color(forKey: chat.person), size: 40)
                }
                VStack(alignment: .leading, spacing: DS.Space.xxs) {
                    HStack(spacing: DS.Space.xxs) {
                        Text(name).font(chat.unread > 0 ? DS.Font.bodyStrong : DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                        if chat.muted {
                            Image(systemName: "bell.slash").font(.system(size: 10, weight: .semibold)).foregroundStyle(DS.Color.textTertiary)
                                .accessibilityHidden(true)
                        }
                        Spacer(minLength: DS.Space.xxs)
                        if let last = chat.last {
                            Text(ChatFormat.when(last.sent, locale: locale)).font(DS.Font.footnote).monospacedDigit().foregroundStyle(DS.Color.textTertiary)
                        }
                    }
                    HStack(spacing: DS.Space.xxs) {
                        Text(preview(chat)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(2)
                        Spacer(minLength: DS.Space.xxs)
                        CountBadge(count: chat.unread)
                    }
                }
            }
            .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
            .background(selected ? DS.Color.surfaceRaised : .clear, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .padding(.horizontal, DS.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityValue(chat.unread > 0 ? String(format: loc.t("friends.chat.unread"), String(chat.unread)) : preview(chat))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .padTarget("chats.chat." + chat.person, scope: "main", radius: DS.Radius.chip) { navigation.chat = chat.person }
    }

    private func preview(_ chat: ChatConversation) -> String {
        guard let last = chat.last else { return "" }
        let line: String
        if !last.text.isEmpty {
            line = last.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        } else if let first = last.attachments.first {
            line = last.attachments.count > 1 ? String(format: loc.t("friends.chat.files"), String(last.attachments.count))
                : loc.t(ChatFormat.kindKey(first))
        } else {
            line = ""
        }
        return last.mine ? String(format: loc.t("friends.chat.you"), line) : line
    }
}

enum ChatFormat {
    static func when(_ date: Date, locale: Locale) -> String {
        Calendar.current.isDateInToday(date)
            ? date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
            : date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
    }

    static func kindKey(_ attachment: ChatAttachment) -> String {
        attachment.isImage ? "friends.chat.pictureMessage"
            : attachment.isVideo ? "friends.chat.videoMessage"
            : attachment.isAudio ? "friends.chat.audioMessage"
            : "friends.chat.fileMessage"
    }

    static func size(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .file)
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
