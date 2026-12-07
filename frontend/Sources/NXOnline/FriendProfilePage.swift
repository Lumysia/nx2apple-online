import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct FriendProfilePage: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    private let target: OnlineNavigation.Profile
    private let games: [OnlineGame]
    @EnvironmentObject private var loc: Localizer
    @State private var renaming = false
    @State private var nameDraft = ""
    @State private var asking: NextendoFriendAction?
    @State private var invited = false

    init(friends: OnlineFriends, target: OnlineNavigation.Profile, games: [OnlineGame]) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.target = target
        self.games = games
    }

    private var friend: OnlinePlayer? { friends.list.friends.first { $0.key == target.key } }
    private var player: OnlinePlayer? {
        friend ?? (friends.list.requests + friends.list.sent + friends.blocked).first { $0.key == target.key } ?? target.fallback
    }
    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }
    private var myRoom: OnlineRoom? {
        guard let room = p2p.room, !room.isPublic, !room.code.isEmpty else { return nil }
        return room
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            Button(action: back) { Label(loc.t("friends.profile.back"), systemImage: "chevron.left") }
                .buttonStyle(LauncherSecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padTarget("profile.back", scope: "main", activate: back)
            if let player {
                header(player)
                actions(player)
                if let friend { details(friend) }
            } else {
                Text(loc.t("friends.profile.gone")).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
            }
        }
        .onAppear {
            if let friend, friends.histories[friend.key] == nil { Task { await friends.loadHistory(of: friend) } }
        }
    }

    private func back() { OnlineNavigation.shared.closeProfile() }

    private func header(_ player: OnlinePlayer) -> some View {
        HStack(alignment: .center, spacing: DS.Space.l) {
            FriendAvatar(player, friends: friends, status: player.presence.status, size: 96)
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                Text(player.displayName).font(DS.Font.title).foregroundStyle(DS.Color.textPrimary).lineLimit(2)
                Text(loc.presence(player.presence)).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
                if !player.friendCode.isEmpty {
                    Text("\(loc.t("nextendo.friends.code")) \(player.friendCode)").font(DS.Font.callout).monospacedDigit()
                        .foregroundStyle(DS.Color.textTertiary).textSelection(.enabled)
                }
                if friend != nil, player.key.p2p != nil { calledName(player) }
            }
        }
    }

    @ViewBuilder private func calledName(_ player: OnlinePlayer) -> some View {
        if renaming {
            HStack(spacing: DS.Space.s) {
                OnlineField(placeholder: player.displayName, text: $nameDraft, label: loc.t("friends.profile.calledLabel"), onSubmit: { rename(player) })
                    .frame(maxWidth: 260)
                    .onExitCommand { renaming = false }
                Button(loc.t("nextendo.friends.nameSave")) { rename(player) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("profile.rename.save", scope: "main") { rename(player) }
                Button(loc.t("nextendo.friends.cancel")) { renaming = false }
                    .buttonStyle(LauncherSecondaryButtonStyle())
            }
        } else {
            HStack(spacing: DS.Space.xs) {
                Text(String(format: loc.t("friends.profile.called"), player.username.isEmpty ? player.displayName : player.username))
                    .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                Button(loc.t("friends.profile.rename")) { startRename(player) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("profile.rename", scope: "main") { startRename(player) }
            }
        }
    }

    private func startRename(_ player: OnlinePlayer) {
        nameDraft = player.username.isEmpty ? player.displayName : player.username
        renaming = true
    }

    private func rename(_ player: OnlinePlayer) {
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = false
        guard !name.isEmpty, name != player.username else { return }
        Task { await p2p.renameFriend(player, to: name) }
    }

    private func actions(_ player: OnlinePlayer) -> some View {
        HStack(spacing: DS.Space.s) {
            if let person = player.key.p2p, friend != nil {
                Button { OnlineNavigation.shared.openChat(with: person) } label: {
                    LauncherHeroActionLabel(title: loc.t("friends.chat.message"), symbol: "bubble.left.fill")
                }
                .buttonStyle(LauncherActionButtonStyle())
                .padTarget("profile.message", scope: "main") { OnlineNavigation.shared.openChat(with: person) }
            }
            if let room = player.presence.room, p2p.room?.link != room {
                Button(loc.t("nextendo.rooms.friendJoin")) { join(room) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("profile.join", scope: "main") { join(room) }
            }
            if let person = player.key.p2p, friend != nil {
                Button(loc.t(invited ? "friends.profile.invited" : "friends.profile.invite")) { invite(person) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .disabled(myRoom == nil || invited)
                    .help(myRoom == nil ? loc.t("friends.profile.inviteNoRoom") : "")
                    .padTarget("profile.invite", scope: "main", enabled: myRoom != nil && !invited) { invite(person) }
            }
        }
    }

    private func join(_ room: String) {
        Task { await OnlineLinks.join(room, friends: p2p) }
    }

    private func invite(_ person: String) {
        guard let room = myRoom else { return }
        Task { if await p2p.send(room.link, to: person) { invited = true } }
    }

    private func details(_ friend: OnlinePlayer) -> some View {
        let history = friends.histories[friend.key] ?? []
        let mine = Set(games.map { $0.titleID.uppercased() })
        let both = history.filter { mine.contains($0.titleID.uppercased()) }
        return VStack(alignment: .leading, spacing: DS.Space.l) {
            if !both.isEmpty {
                CardGroup(loc.t("friends.profile.bothHave")) {
                    ForEach(Array(both.prefix(8).enumerated()), id: \.element.id) { index, game in
                        if index > 0 { CardDivider() }
                        CardRow(game.name, detail: loc.played(game)) { EmptyView() }
                    }
                }
            }
            if !history.isEmpty {
                CardGroup(loc.t("nextendo.friends.history")) {
                    ForEach(Array(history.prefix(5).enumerated()), id: \.element.id) { index, game in
                        if index > 0 { CardDivider() }
                        CardRow(game.name, detail: loc.played(game)) { EmptyView() }
                    }
                }
            }
            if let since = friend.since {
                CardGroup("") {
                    CardRow(loc.t("friends.profile.since"), detail: since.formatted(Date.FormatStyle(date: .long, time: .omitted).locale(locale))) { EmptyView() }
                }
            }
            manage(friend)
        }
    }

    private func manage(_ friend: OnlinePlayer) -> some View {
        CardGroup(loc.t("friends.profile.manage")) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                if let asking {
                    let blocking = asking == .block
                    DSRowMessageView(.warning(String(format: loc.t(blocking ? "nextendo.friends.blockAsk" : "nextendo.friends.removeAsk"),
                                                     friend.displayName)))
                    DSSheetConfirmButtons(cancelTitle: loc.t("nextendo.friends.cancel"),
                                          confirmTitle: loc.t(blocking ? "nextendo.friends.block" : "nextendo.friends.remove"),
                                          role: .destructive, scope: "friends.confirm", cancel: { self.asking = nil },
                                          confirm: { act(asking, friend) })
                } else {
                    HStack(spacing: DS.Space.s) {
                        Button(loc.t(friend.favorite ? "nextendo.friends.unfavorite" : "nextendo.friends.favorite")) {
                            Task { await friends.setFavorite(!friend.favorite, for: friend) }
                        }
                        .padTarget("profile.favorite", scope: "main") { Task { await friends.setFavorite(!friend.favorite, for: friend) } }
                        if friend.key.p2p != nil {
                            Button(loc.t(friend.muted ? "friends.unmute" : "friends.mute")) {
                                Task { await p2p.setMuted(!friend.muted, for: friend) }
                            }
                            .padTarget("profile.mute", scope: "main") { Task { await p2p.setMuted(!friend.muted, for: friend) } }
                        }
                        Spacer(minLength: DS.Space.s)
                        Button(loc.t("nextendo.friends.block")) { asking = .block }
                            .padTarget("profile.block", scope: "main") { asking = .block }
                        Button(loc.t("nextendo.friends.remove")) { asking = .remove }
                            .padTarget("profile.remove", scope: "main") { asking = .remove }
                    }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func act(_ action: NextendoFriendAction, _ friend: OnlinePlayer) {
        asking = nil
        Task {
            await friends.perform(action, on: friend)
            back()
        }
    }
}
