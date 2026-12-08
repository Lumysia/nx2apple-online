import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import OnlineKit

extension OnlineFriends {
    func player(person: String) -> OnlinePlayer? {
        (list.friends + list.requests + list.sent + blocked).first { $0.key.p2p == person }
    }
}

package struct FriendsPage: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var navigation: OnlineNavigation
    @EnvironmentObject private var loc: Localizer
    @State private var search = ""

    static let listWidth: CGFloat = 300

    package init(friends: OnlineFriends = .shared, navigation: OnlineNavigation = .shared) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        _navigation = ObservedObject(wrappedValue: navigation)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            HStack(alignment: .firstTextBaseline, spacing: DS.Space.s) {
                CardPageHeading(loc.t("online.friends.title"), note: "")
                if friends.loading { ProgressView().controlSize(.small) }
                Spacer(minLength: DS.Space.s)
                if p2p.ready {
                    Button(action: openAdding) { Label(loc.t("online.friends.add"), systemImage: "person.badge.plus") }
                        .buttonStyle(LauncherSecondaryButtonStyle())
                        .padTarget("friends.add", scope: "main", activate: openAdding)
                }
            }
            HStack(alignment: .top, spacing: DS.Space.l) {
                list.frame(width: Self.listWidth).frame(maxHeight: .infinity).friendsPanel()
                detail.frame(maxWidth: .infinity, maxHeight: .infinity).friendsPanel()
            }
        }
        .padding(.horizontal, DS.Space.xl).padding(.top, DS.Space.xl).padding(.bottom, DS.Space.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DS.Color.background)
        .task {
            await p2p.open()
            while !Task.isCancelled {
                await friends.reload()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    private func openAdding() {
        navigation.profile = nil
        navigation.adding = true
    }

    // MARK: The conversation side

    @ViewBuilder private var detail: some View {
        if p2p.offline {
            LauncherPageScroll(memoryKey: "friends.setup") { OfflineProfileCard() }
        } else if !p2p.ready {
            LauncherPageScroll(memoryKey: "friends.setup") { PlayerSetupCard(p2p: p2p) }
        } else if let target = navigation.profile {
            LauncherPageScroll(memoryKey: "friends.profile") { FriendProfilePage(friends: friends, target: target).id(target.key) }
        } else if navigation.adding || (navigation.chat == nil && friends.list.friends.isEmpty) {
            LauncherPageScroll(memoryKey: "friends.add") { AddFriendCards(friends: friends) }
        } else if let person = navigation.chat {
            ChatThread(friends: friends, person: person).id(person)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        VStack(spacing: DS.Space.s) {
            Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 40, weight: .light)).foregroundStyle(DS.Color.textTertiary)
            Text(loc.t("friends.chat.pick")).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(DS.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: The list

    private func matches(_ player: OnlinePlayer) -> Bool {
        let words = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty || player.displayName.localizedCaseInsensitiveContains(words) || player.ownName.localizedCaseInsensitiveContains(words)
    }

    private var sorted: [OnlinePlayer] { friends.list.sortedFriends.filter(matches) }
    private var online: [OnlinePlayer] { sorted.filter { $0.presence.status != .offline } }
    private var offline: [OnlinePlayer] { sorted.filter { $0.presence.status == .offline } }
    private var waiting: [OnlinePlayer] { (friends.list.requests + friends.list.sent).filter(matches) }

    private var strangers: [String] {
        let known = Set((friends.list.friends + friends.list.requests + friends.list.sent).compactMap(\.key.p2p))
        let words = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return p2p.chatList.map(\.person).filter { !known.contains($0) }
            .filter { words.isEmpty || name(of: $0).localizedCaseInsensitiveContains(words) }
    }

    private func name(of person: String) -> String {
        friends.player(person: person)?.displayName ?? loc.t("friends.chat.someone")
    }

    private var list: some View {
        VStack(spacing: 0) {
            searchField.padding(DS.Space.s)
            Rectangle().fill(LauncherPalette.cardBorder).frame(height: 1)
            if !p2p.ready {
                Text(loc.t("friends.chat.noPlayer")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .padding(DS.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if !waiting.isEmpty {
                            section(loc.t("online.friends.requests"), count: friends.list.requests.count)
                            ForEach(waiting, id: \.key) { requestRow($0) }
                        }
                        if !online.isEmpty {
                            section(loc.t("online.friends.online"), count: online.count)
                            ForEach(online, id: \.key) { friendRow($0) }
                        }
                        if !offline.isEmpty {
                            section(loc.t("online.friends.offline"), count: offline.count)
                            ForEach(offline, id: \.key) { friendRow($0) }
                        }
                        if !strangers.isEmpty {
                            section(loc.t("friends.list.others"), count: strangers.count)
                            ForEach(strangers, id: \.self) { strangerRow($0) }
                        }
                        if friends.list.friends.isEmpty && waiting.isEmpty {
                            Text(loc.t("online.friends.none")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true).padding(DS.Space.m)
                        } else if sorted.isEmpty && waiting.isEmpty && strangers.isEmpty {
                            Text(loc.t("friends.chat.noMatch")).font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary).padding(DS.Space.m)
                        }
                    }
                    .padding(.bottom, DS.Space.s)
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: DS.Space.xs) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(DS.Color.textTertiary)
            TextField(loc.t("friends.list.search"), text: $search)
                .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                .accessibilityLabel(loc.t("friends.list.search"))
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(DS.Color.textTertiary) }
                    .buttonStyle(.plain).accessibilityLabel(loc.t("library.clearSearch"))
            }
        }
        .padding(.horizontal, DS.Space.s).frame(height: LauncherControl.height)
        .launcherControlSurface(in: DSPill())
        .padTarget("friends.search", scope: "main", radius: LauncherControl.height / 2)
    }

    private func section(_ title: String, count: Int) -> some View {
        HStack(spacing: DS.Space.xxs) {
            Text(title).font(DS.Font.footnote.weight(.semibold)).foregroundStyle(DS.Color.textSecondary)
            if count > 0 { Text(String(count)).font(DS.Font.footnote).monospacedDigit().foregroundStyle(DS.Color.textTertiary) }
        }
        .padding(.horizontal, DS.Space.m).padding(.top, DS.Space.m).padding(.bottom, DS.Space.xxs)
        .accessibilityAddTraits(.isHeader)
    }

    private func rowShell<Content: View>(selected: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: DS.Space.s) { content() }
            .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
            .background(selected ? DS.Color.surfaceRaised : .clear, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .padding(.horizontal, DS.Space.xs)
            .contentShape(Rectangle())
    }

    private func friendRow(_ friend: OnlinePlayer) -> some View {
        let person = friend.key.p2p ?? ""
        let unread = p2p.unread(from: person)
        let selected = navigation.chat == person && navigation.profile == nil && !navigation.adding
        let open = { open(person) }
        return Button(action: open) {
            rowShell(selected: selected) {
                FriendAvatar(friend, friends: friends, status: friend.presence.status, size: 36)
                VStack(alignment: .leading, spacing: DS.Space.xxs) {
                    HStack(spacing: DS.Space.xxs) {
                        Text(friend.displayName).font(unread > 0 ? DS.Font.bodyStrong : DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                        if friend.favorite {
                            Image(systemName: "star.fill").font(.system(size: 9, weight: .semibold)).foregroundStyle(DS.Color.symbolDefault).accessibilityHidden(true)
                        }
                        if friend.muted {
                            Image(systemName: "bell.slash").font(.system(size: 10, weight: .semibold)).foregroundStyle(DS.Color.textTertiary).accessibilityHidden(true)
                        }
                    }
                    Text(loc.presence(friend.presence)).font(DS.Font.footnote)
                        .foregroundStyle(friend.presence.status == .playing ? DS.Color.statusSuccess : DS.Color.textSecondary).lineLimit(1)
                }
                Spacer(minLength: DS.Space.xxs)
                CountBadge(count: unread)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(loc.t("friends.profile.open")) { navigation.openProfile(friend) }
            if let room = friend.presence.room, p2p.room?.link != room {
                Button(loc.t("online.rooms.friendJoin")) { Task { await OnlineLinks.join(room, friends: p2p) } }
            }
        }
        .accessibilityLabel(friend.displayName)
        .accessibilityValue(unread > 0 ? String(format: loc.t("friends.chat.unread"), String(unread)) : loc.presence(friend.presence))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .padTarget("friends.friend.\(friend.key.tag)", scope: "main", radius: DS.Radius.chip, activate: open)
    }

    private func requestRow(_ player: OnlinePlayer) -> some View {
        let incoming = friends.list.requests.contains { $0.key == player.key }
        return rowShell(selected: false) {
            FriendAvatar(player, friends: friends, status: nil, size: 36)
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(player.displayName).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Text(loc.t(incoming ? "friends.list.wantsYou" : "online.friends.waiting")).font(DS.Font.footnote)
                    .foregroundStyle(DS.Color.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: DS.Space.xxs)
            if incoming {
                Button { act(.decline, player) } label: { Image(systemName: "xmark") }
                    .buttonStyle(LauncherIconButtonStyle(size: 28))
                    .help(loc.t("online.friends.decline")).accessibilityLabel(loc.t("online.friends.decline"))
                    .padTarget("friends.decline.\(player.key.tag)", scope: "main") { act(.decline, player) }
                Button { act(.accept, player) } label: { Image(systemName: "checkmark") }
                    .buttonStyle(LauncherIconButtonStyle(size: 28, selected: true))
                    .help(loc.t("online.friends.accept")).accessibilityLabel(loc.t("online.friends.accept"))
                    .padTarget("friends.accept.\(player.key.tag)", scope: "main") { act(.accept, player) }
            }
        }
    }

    private func strangerRow(_ person: String) -> some View {
        let unread = p2p.unread(from: person)
        let selected = navigation.chat == person && navigation.profile == nil && !navigation.adding
        let open = { open(person) }
        return Button(action: open) {
            rowShell(selected: selected) {
                FriendAvatar(url: nil, name: name(of: person), color: AvatarAnimals.color(forKey: person), size: 36)
                Text(name(of: person)).font(unread > 0 ? DS.Font.bodyStrong : DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Spacer(minLength: DS.Space.xxs)
                CountBadge(count: unread)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name(of: person))
        .padTarget("friends.chat.\(person)", scope: "main", radius: DS.Radius.chip, activate: open)
    }

    private func open(_ person: String) {
        navigation.adding = false
        navigation.profile = nil
        navigation.chat = person
    }

    private func act(_ action: FriendAction, _ player: OnlinePlayer) {
        Task { await friends.perform(action, on: player) }
    }
}

struct AddFriendCards: View {
    @ObservedObject var friends: OnlineFriends
    @EnvironmentObject private var loc: Localizer
    @State private var code = ""

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xl) {
        Text(loc.t("friends.add.note")).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        CardGroup(loc.t("friends.add.paste")) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                Text(loc.t("online.friends.addNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Space.s) {
                    OnlineField(placeholder: "nx2a-online://friend/…", text: $code, label: loc.t("online.friends.code"), onSubmit: send)
                    Button(loc.t("online.friends.send"), action: send)
                        .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
                        .padTarget("friends.send", scope: "main", activate: send)
                        .launcherRowControls()
                }
                if let notice = friends.notice {
                    DSRowMessageView(.warning(loc.online(notice)))
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        CardGroup(loc.t("friends.add.yours"), footnote: loc.t("friends.add.yoursNote")) {
            PlayerRow(name: friends.me?.displayName ?? "", detail: friends.me.map { "\(loc.t("online.friends.code")) \($0.friendCode)" } ?? "", code: true) {
                CopyButton(id: "friends.copy", title: loc.t("online.friends.copy"), copiedTitle: loc.t("online.friends.copied"), action: copyInvite)
                    .disabled(friends.invite.isEmpty)
                    .padTarget("friends.copy", scope: "main", activate: copyInvite)
            }
        }
        }
    }

    private func send() {
        Task { if await friends.sendRequest(code) { code = "" } }
    }

    private func copyInvite() {
        guard !friends.invite.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(friends.invite, forType: .string)
        CopyFeedback.shared.flash("friends.copy")
    }
}

extension View {
    func friendsPanel() -> some View {
        background(LauncherPalette.card, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.card))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card).strokeBorder(LauncherPalette.cardBorder))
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
