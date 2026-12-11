import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

struct FriendProfilePage: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    private let target: OnlineNavigation.Profile
    @EnvironmentObject private var loc: Localizer
    @State private var renaming = false
    @State private var nameDraft = ""
    @State private var asking: FriendAction?

    init(friends: OnlineFriends, target: OnlineNavigation.Profile) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.target = target
    }

    private var friend: Person? { friends.list.friends.first { $0.id == target.person } }
    private var player: Person? {
        friend ?? (friends.list.requests + friends.list.sent + friends.blocked).first { $0.id == target.person } ?? target.fallback
    }
    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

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
    }

    private func back() { OnlineNavigation.shared.closeProfile() }

    private func header(_ player: Person) -> some View {
        HStack(alignment: .center, spacing: DS.Space.l) {
            FriendAvatar(player, friends: friends, status: player.status, size: 96)
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                Text(player.displayName).font(DS.Font.title).foregroundStyle(DS.Color.textPrimary).lineLimit(2)
                Text(loc.presence(player.playing)).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
                if !player.friendCode.isEmpty { friendCode(player.friendCode) }
                if friend != nil { calledName(player) }
            }
        }
    }

    private func friendCode(_ code: String) -> some View {
        HStack(spacing: DS.Space.s) {
            Text(loc.t("online.friends.code")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
            Text(code).font(DS.Font.callout).monospacedDigit().foregroundStyle(DS.Color.textPrimary).textSelection(.enabled)
            CopyButton(id: "profile.friendCode", title: loc.t("friends.add.copyCode"), copiedTitle: loc.t("online.friends.copied")) { copy(code) }
                .buttonStyle(LauncherSecondaryButtonStyle())
                .padTarget("profile.friendCode", scope: "main") { copy(code) }
        }
    }

    private func copy(_ code: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        CopyFeedback.shared.flash("profile.friendCode")
    }

    @ViewBuilder private func calledName(_ player: Person) -> some View {
        if renaming {
            HStack(spacing: DS.Space.s) {
                OnlineField(placeholder: player.displayName, text: $nameDraft, label: loc.t("friends.profile.calledLabel"), onSubmit: { rename(player) })
                    .frame(maxWidth: 260)
                    .onExitCommand { renaming = false }
                Button(loc.t("online.friends.nameSave")) { rename(player) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("profile.rename.save", scope: "main") { rename(player) }
                Button(loc.t("online.friends.cancel")) { renaming = false }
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

    private func startRename(_ player: Person) {
        nameDraft = player.username.isEmpty ? player.displayName : player.username
        renaming = true
    }

    private func rename(_ player: Person) {
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = false
        guard !name.isEmpty, name != player.username else { return }
        Task { await p2p.renameFriend(player, to: name) }
    }

    private func actions(_ player: Person) -> some View {
        HStack(spacing: DS.Space.s) {
            ForEach(FriendPageAction.allCases, id: \.self) { action($0, player) }
        }
    }

    @ViewBuilder private func action(_ action: FriendPageAction, _ player: Person) -> some View {
        switch action {
        case .message:
            if friend != nil {
                let person = player.id
                Button { OnlineNavigation.shared.openChat(with: person) } label: {
                    LauncherHeroActionLabel(title: loc.t("friends.chat.message"), symbol: "bubble.left.fill")
                }
                .buttonStyle(LauncherActionButtonStyle())
                .padTarget("profile.message", scope: "main") { OnlineNavigation.shared.openChat(with: person) }
            }
        case .join:
            if let room = p2p.joinableRoom(of: player) {
                Button(loc.t("online.rooms.friendJoin")) { join(room) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .disabled(p2p.roomBusy)
                    .padTarget("profile.join", scope: "main", enabled: !p2p.roomBusy) { join(room) }
            }
        case .playTogether:
            if friend != nil { PlayTogetherMenu(p2p: p2p, conversation: player.id) }
        }
    }

    private func join(_ room: String) {
        Task { await OnlineLinks.join(room, friends: p2p) }
    }

    private func details(_ friend: Person) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            if let since = friend.since {
                CardGroup("") {
                    CardRow(loc.t("friends.profile.since"), detail: since.formatted(Date.FormatStyle(date: .long, time: .omitted).locale(locale))) { EmptyView() }
                }
            }
            manage(friend)
        }
    }

    private func manage(_ friend: Person) -> some View {
        CardGroup(loc.t("friends.profile.manage")) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                if let asking {
                    let blocking = asking == .block
                    DSRowMessageView(.warning(String(format: loc.t(blocking ? "online.friends.blockAsk" : "online.friends.removeAsk"),
                                                     friend.displayName)))
                    DSSheetConfirmButtons(cancelTitle: loc.t("online.friends.cancel"),
                                          confirmTitle: loc.t(blocking ? "online.friends.block" : "online.friends.remove"),
                                          role: .destructive, scope: "friends.confirm", cancel: { self.asking = nil },
                                          confirm: { act(asking, friend) })
                } else {
                    HStack(spacing: DS.Space.s) {
                        ForEach(FriendManageAction.allCases.filter { !$0.destructive }, id: \.self) { manage($0, friend) }
                        Spacer(minLength: DS.Space.s)
                        ForEach(FriendManageAction.allCases.filter(\.destructive), id: \.self) { manage($0, friend) }
                    }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    @ViewBuilder private func manage(_ action: FriendManageAction, _ friend: Person) -> some View {
        switch action {
        case .favorite:
            Button(loc.t(friend.favorite ? "online.friends.unfavorite" : "online.friends.favorite")) {
                Task { await friends.setFavorite(!friend.favorite, for: friend) }
            }
            .padTarget("profile.favorite", scope: "main") { Task { await friends.setFavorite(!friend.favorite, for: friend) } }
        case .mute:
            Button(loc.t(friend.muted ? "friends.unmute" : "friends.mute")) {
                Task { await p2p.setMuted(!friend.muted, for: friend) }
            }
            .padTarget("profile.mute", scope: "main") { Task { await p2p.setMuted(!friend.muted, for: friend) } }
        case .block:
            Button(loc.t("online.friends.block")) { asking = .block }
                .buttonStyle(DSDestructiveButtonStyle())
                .padTarget("profile.block", scope: "main") { asking = .block }
        case .remove:
            Button(loc.t("online.friends.remove")) { asking = .remove }
                .buttonStyle(DSDestructiveButtonStyle())
                .padTarget("profile.remove", scope: "main") { asking = .remove }
        }
    }

    private func act(_ action: FriendAction, _ friend: Person) {
        asking = nil
        Task {
            await friends.perform(action, on: friend)
            back()
        }
    }
}
