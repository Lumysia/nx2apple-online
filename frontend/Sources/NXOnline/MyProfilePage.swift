import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

package struct MyProfilePage: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var presence: OnlinePresenceFeed
    @ObservedObject private var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var nameDraft = ""
    @State private var renaming = false
    @State private var choosingAvatar = false

    @MainActor package init(friends: OnlineFriends = .shared, presence: OnlinePresenceFeed = .shared) {
        self.friends = friends
        self.presence = presence
        p2p = friends.p2p
    }

    package var body: some View {
        LauncherPageScroll(memoryKey: "profile") {
            CardPageHeading(loc.t("profile.title"), note: loc.t("profile.note"))
            ForEach(MyProfilePart.allCases, id: \.self) { part in
                section(part)
            }
        }
        .task { await p2p.open() }
    }

    @ViewBuilder private func section(_ part: MyProfilePart) -> some View {
        switch part {
        case .players:
            ProfilesCard()
        case .recoveryPhrase:
            if p2p.ready, !p2p.offline, let phrase = p2p.recoveryPhrase { RecoveryPhraseCard(p2p: p2p, phrase: phrase) }
        case .player:
            if p2p.offline {
                OfflineProfileCard()
            } else if p2p.ready {
                profile
            } else {
                PlayerSetupCard(p2p: p2p)
            }
        case .blocked:
            if p2p.ready, !p2p.offline, !friends.blocked.isEmpty { blocked }
        case .thisDevice:
            if p2p.ready, !p2p.offline { ThisDeviceCard(p2p: p2p) }
        case .onlineSettings:
            CardGroup(loc.t("online.settings.title")) {
                CardRow(loc.t("online.settings.title"), detail: loc.t("online.settings.note"), open: false) {
                    Button(loc.t("online.settings.open"), action: OnlineNavigation.shared.openSettings)
                        .padTarget("profile.onlineSettings", scope: "main", activate: OnlineNavigation.shared.openSettings)
                }
            }
            .buttonStyle(LauncherSecondaryButtonStyle())
        }
    }

    private var profile: some View {
        CardGroup(loc.t("profile.player"), footnote: loc.t("profile.playerNote")) {
            HStack(spacing: DS.Space.s) {
                Button { choosingAvatar.toggle() } label: {
                    FriendAvatar(url: friends.me.flatMap(friends.avatarURL), name: friends.me?.displayName ?? "", color: friends.me?.color,
                                 emoji: friends.me?.avatarEmoji, status: presence.visibility.status, size: 48)
                        .overlay(alignment: .bottomLeading) {
                            Image(systemName: "pencil.circle.fill").font(.system(size: 15)).symbolRenderingMode(.palette)
                                .foregroundStyle(DS.Color.textPrimary, DS.Color.surface)
                        }
                }
                .buttonStyle(.plain).launcherHover()
                .help(loc.t("friends.avatar.change")).accessibilityLabel(loc.t("friends.avatar.change"))
                .padTarget("friends.avatar", scope: "main") { choosingAvatar.toggle() }
                .popover(isPresented: $choosingAvatar, arrowEdge: .bottom) {
                    AvatarChooser { choosingAvatar = false }.environmentObject(loc)
                }
                .padding(.leading, DS.Space.m)
                if renaming {
                    HStack(spacing: DS.Space.s) {
                        OnlineField(placeholder: p2p.name, text: $nameDraft, label: loc.t("online.friends.name"), onSubmit: saveName)
                            .onExitCommand { renaming = false }
                        Button(loc.t("online.friends.nameSave"), action: saveName)
                            .padTarget("friends.name", scope: "main", activate: saveName)
                            .launcherRowControls()
                    }
                    .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
                } else {
                    PlayerRow(name: friends.me?.displayName ?? "", detail: friends.me.map { "\(loc.t("online.friends.code")) \($0.friendCode)" } ?? "",
                              code: true, rename: { nameDraft = p2p.name; renaming = true },
                              copyDetail: (loc.t("friends.add.copyCode"), { OwnFriendCode.copy(friends) })) {
                        CopyButton(id: OwnFriendCode.copiedID, title: loc.t("friends.add.copyCode"), copiedTitle: loc.t("online.friends.copied")) { OwnFriendCode.copy(friends) }
                            .disabled(friends.me?.friendCode.isEmpty ?? true)
                            .padTarget("profile.copyCode", scope: "main") { OwnFriendCode.copy(friends) }
                        CopyButton(id: "profile.copy", title: loc.t("online.friends.copy"), copiedTitle: loc.t("online.friends.copied"), action: copyCode)
                            .buttonStyle(DSPrimaryButtonStyle())
                            .disabled(friends.me == nil)
                            .padTarget("profile.copy", scope: "main", activate: copyCode)
                    }
                }
            }
            CardDivider()
            CardRow(loc.t("online.friends.status"), detail: visibilityNote) {
                LauncherSegmented(options: [(OnlinePresenceFeed.Visibility.playing.rawValue, loc.t("online.friends.status.playing")),
                                            (OnlinePresenceFeed.Visibility.online.rawValue, loc.t("online.friends.status.online")),
                                            (OnlinePresenceFeed.Visibility.offline.rawValue, loc.t("online.friends.status.offline"))],
                                  selection: presence.visibility.rawValue) { value in
                    presence.visibility = OnlinePresenceFeed.Visibility(rawValue: value) ?? .playing
                }
                .frame(width: 360)
                .padTarget("friends.status", scope: "main") { cycleVisibility() }
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func saveName() {
        let draft = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = false
        guard !draft.isEmpty, draft != p2p.name else { return }
        Task { await p2p.setName(draft) }
    }

    private var visibilityNote: String {
        switch presence.visibility {
        case .playing: return loc.t("online.friends.statusNote.playing")
        case .online: return loc.t("online.friends.statusNote.online")
        case .offline: return loc.t("online.friends.statusNote.offline")
        }
    }

    private func cycleVisibility() {
        let all = OnlinePresenceFeed.Visibility.allCases
        presence.visibility = all[((all.firstIndex(of: presence.visibility) ?? 0) + 1) % all.count]
    }

    private func copyCode() {
        guard !friends.invite.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(friends.invite, forType: .string)
        CopyFeedback.shared.flash("profile.copy")
    }

    private var blocked: some View {
        CardGroup(loc.t("online.friends.blocked")) {
            rows(friends.blocked) { player in
                Button(loc.t("online.friends.unblock")) { act(.unblock, player) }
                    .padTarget("friends.unblock.\(player.id)", scope: "main") { act(.unblock, player) }
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func rows<Trailing: View>(_ players: [Person], detail: ((Person) -> String)? = nil,
                                      @ViewBuilder trailing: @escaping (Person) -> Trailing) -> some View {
        ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
            if index > 0 { CardDivider() }
            row(player, detail: detail?(player) ?? player.friendCode, code: detail == nil) { trailing(player) }
        }
    }

    private func row<Trailing: View>(_ player: Person, detail: String, code: Bool = false, open: Bool? = nil,
                                     @ViewBuilder trailing: @escaping () -> Trailing) -> some View {
        HStack(spacing: 0) {
            FriendAvatar(player, friends: friends, status: player.status)
                .padding(.leading, DS.Space.m)
            PlayerRow(name: player.displayName, detail: detail, code: code, open: open, trailing: trailing)
        }
    }

    private func act(_ action: FriendAction, _ player: Person) {
        Task { await friends.perform(action, on: player) }
    }
}

struct ProfilesCard: View {
    @ObservedObject private var sync = ProfileSync.shared

    var body: some View {
        if let players = sync.players { ProfilesRow(sync: sync, players: players) }
    }
}

private struct ProfilesRow: View {
    @ObservedObject var sync: ProfileSync
    @ObservedObject var players: PlayerProfileStore
    @ObservedObject private var profiles = OnlineProfiles.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        CardGroup(loc.t("profiles.title")) {
            HStack(spacing: DS.Space.s) {
                profiles.picture(of: players.activeID, size: 40).padding(.leading, DS.Space.m)
                PlayerRow(name: players.displayName(players.active), detail: loc.t(profiles.currentIsOnline ? "profile.onlineProfile" : "profiles.local")) {
                    if !hasPlayerCard {
                        Button(loc.t("profiles.edit")) { sync.openEditor() }
                            .padTarget("profile.edit", scope: "main") { sync.openEditor() }
                    }
                    Button(loc.t("profile.switch")) { sync.openSwitcher() }
                        .padTarget("profile.switch", scope: "main") { sync.openSwitcher() }
                }
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private var hasPlayerCard: Bool { !p2p.offline && p2p.ready }
}
