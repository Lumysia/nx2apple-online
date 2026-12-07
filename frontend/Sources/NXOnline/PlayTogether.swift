import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import NextendoKit

package struct PlayTogether<Label: View>: View {
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var seen = RoomChatSeen.shared
    @EnvironmentObject private var loc: Localizer
    @State private var open = false
    private let titleID: String
    private let name: String
    private let version: String?
    private let play: () -> Void
    private let label: (@escaping () -> Void) -> Label

    package init(titleID: String, name: String, version: String? = nil, p2p: P2PFriends = .shared, play: @escaping () -> Void,
                 @ViewBuilder label: @escaping (@escaping () -> Void) -> Label) {
        self.titleID = titleID
        self.name = name
        self.version = version
        self.p2p = p2p
        self.play = play
        self.label = label
    }

    package var body: some View {
        label { open = true }
            .overlay(alignment: .topTrailing) {
                if !open, let room = p2p.room, room.titleID == titleID.uppercased(), seen.unread(room) {
                    Circle().fill(DS.Color.accent).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(DS.Color.background, lineWidth: 1.5))
                        .offset(x: -2, y: 2)
                        .allowsHitTesting(false)
                        .accessibilityLabel(loc.t("nextendo.rooms.chat.unread"))
                }
            }
            .popover(isPresented: $open, arrowEdge: .bottom) {
                PlayTogetherPanel(titleID: titleID, name: name, version: version, p2p: p2p, play: play)
            }
    }
}

package struct PlayTogetherPanel: View {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var link = ""
    @State private var busy = false
    let titleID: String
    let name: String
    let version: String?
    let play: () -> Void

    package init(titleID: String, name: String, version: String? = nil, p2p: P2PFriends = .shared, play: @escaping () -> Void) {
        self.titleID = titleID
        self.name = name
        self.version = LobbyVersion.usable(version)
        self.p2p = p2p
        self.play = play
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text(loc.t("nextendo.rooms.title")).font(DS.Font.headline)
            if let room = p2p.room, room.titleID == titleID.uppercased() {
                current(room)
            } else if p2p.offline {
                Text(loc.t("profiles.offline.rooms")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(loc.t("profiles.goOnline"), action: goOnline)
                    .padTarget("rooms.goOnline", scope: "main", activate: goOnline)
            } else if p2p.phase == .needsSetup {
                Text(loc.t("rooms.needsPlayer")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(loc.t("friends.openTab")) { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
                    .padTarget("rooms.friends", scope: "main") { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
            } else {
                start
            }
            if let notice = p2p.notice, notice == .noRoom || notice == .unreachable || notice == .roomClosed || notice == .roomBack {
                DSRowMessageView(.warning(loc.nextendo(notice, server: "")))
            }
        }
        .padding(DS.Space.l)
        .frame(width: 360)
        .task { await p2p.open() }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func goOnline() {
        let profiles = OnlineProfiles.shared
        let id = profiles.current
        Task { await profiles.goOnline(id) }
    }

    private var start: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            ForEach(p2p.roomOffers(titleID: titleID)) { offer in
                HStack(spacing: DS.Space.s) {
                    Text(String(format: loc.t(offer.ownDevice ? "nextendo.rooms.deviceHosting" : "nextendo.rooms.friendHosting"), offer.host))
                        .font(DS.Font.callout).foregroundStyle(DS.Color.textPrimary).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: DS.Space.s)
                    Button(loc.t("nextendo.rooms.friendJoin")) { join(offer.link) }
                        .disabled(busy)
                        .padTarget("rooms.offer.\(offer.link)", scope: "main") { join(offer.link) }
                }
            }
            Text(String(format: loc.t("nextendo.rooms.hostNote"), name)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: host) { LauncherHeroActionLabel(title: loc.t("nextendo.rooms.open"), symbol: "person.2.fill", loading: busy) }
                .buttonStyle(LauncherActionButtonStyle())
                .disabled(busy)
                .padTarget("rooms.open", scope: "main", activate: host)
            Divider().padding(.vertical, DS.Space.xs)
            Text(loc.t("nextendo.rooms.joinNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s) {
                OnlineField(placeholder: "nx2a-online://room/…", text: $link, label: loc.t("nextendo.rooms.join"), onSubmit: join)
                Button(loc.t("nextendo.rooms.joinButton"), action: join)
                    .disabled(busy || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padTarget("rooms.join", scope: "main", activate: join)
            }
            Divider().padding(.vertical, DS.Space.xs)
            LobbySection(p2p: p2p, titleID: titleID, name: name, version: version, play: play)
        }
    }

    private func current(_ room: OnlineRoom) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            if room.isPublic {
                HStack(spacing: DS.Space.xs) {
                    badge(loc.t("nextendo.lobby.public"))
                    Text(loc.t(room.hosting ? "nextendo.lobby.hostingNote" : "nextendo.lobby.joinedNote"))
                        .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(room.hosting ? loc.t("nextendo.rooms.hostingNote") : loc.t("nextendo.rooms.joinedNote"))
                    .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            members(room)
            roomChat(room)
            if room.hosting && !room.isPublic {
                HStack(spacing: DS.Space.s) {
                    Text(room.code).font(DS.Font.body.monospaced()).textSelection(.enabled)
                    Spacer(minLength: DS.Space.s)
                    CopyButton(id: "rooms.copy", title: loc.t("nextendo.rooms.copy"), copiedTitle: loc.t("nextendo.friends.copied")) { copy(room) }
                        .padTarget("rooms.copy", scope: "main") { copy(room) }
                }
            }
            HStack(spacing: DS.Space.s) {
                Button(action: play) { LauncherHeroActionLabel(title: loc.t("nextendo.rooms.play"), symbol: "play.fill") }
                    .buttonStyle(LauncherActionButtonStyle())
                    .padTarget("rooms.play", scope: "main", activate: play)
                Spacer(minLength: DS.Space.s)
                Button(room.hosting ? loc.t("nextendo.rooms.close") : loc.t("nextendo.rooms.leave")) { p2p.leaveRoom() }
                    .padTarget("rooms.leave", scope: "main") { p2p.leaveRoom() }
            }
        }
    }

    private func roomChat(_ room: OnlineRoom) -> some View {
        RoomChat(p2p: p2p, room: room)
    }

    private func members(_ room: OnlineRoom) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            if room.members.isEmpty {
                Text(loc.t("nextendo.rooms.waiting")).font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary)
            }
            ForEach(room.everyone) { member in
                let mine = room.isMe(member)
                HStack(spacing: DS.Space.s) {
                    let known = p2p.list.friends.first { $0.key.p2p == member.person } ?? (p2p.me?.key.p2p == member.person ? p2p.me : nil)
                    Button { OnlineNavigation.shared.openProfile(p2p.player(for: member)) } label: {
                        HStack(spacing: DS.Space.s) {
                            FriendAvatar(url: p2p.picture(of: known?.avatar), name: member.name, color: AvatarAnimals.color(forKey: member.person),
                                         emoji: known.map(\.avatarEmoji) ?? AvatarAnimals.emoji(AvatarAnimals.animal(forKey: member.person)),
                                         status: member.connected ? .online : .offline, size: 28)
                            Text(member.name.isEmpty ? "…" : member.name).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).launcherHover(enabled: !mine)
                    .disabled(mine)
                    .help(mine ? "" : loc.t("friends.profile.open"))
                    .padTarget("rooms.member.\(member.slot)", scope: "main", enabled: !mine) { OnlineNavigation.shared.openProfile(p2p.player(for: member)) }
                    if member.host { badge(loc.t("nextendo.rooms.hostBadge")) }
                    if mine { badge(loc.t("nextendo.rooms.you")) }
                    Spacer(minLength: DS.Space.s)
                    if !member.connected {
                        Text(loc.t("nextendo.rooms.reconnecting")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    } else if let link = member.link {
                        linkLabel(link)
                    }
                }
                .padding(.horizontal, DS.Space.xs).padding(.vertical, 2)
                .background(mine ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .opacity(member.connected ? 1 : 0.6)
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
            .padding(.horizontal, DS.Space.xs).padding(.vertical, 1)
            .overlay(Capsule().stroke(DS.Color.textTertiary, lineWidth: 1))
    }

    /// This member's link to the host: round trip, and whether it goes direct or through a relay (and where).
    private func linkLabel(_ link: RoomLink) -> some View {
        let ms = String(link.milliseconds)
        let text: String
        if link.direct {
            text = String(format: loc.t("nextendo.rooms.linkDirect"), ms)
        } else if let region = link.regionLabel {
            text = String(format: loc.t("nextendo.rooms.linkRelayRegion"), ms, region)
        } else {
            text = String(format: loc.t("nextendo.rooms.linkRelay"), ms)
        }
        let color: Color = switch link.quality {
        case .good: .green
        case .ok: .yellow
        case .poor: .red
        }
        return HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(DS.Font.callout.monospacedDigit()).foregroundStyle(DS.Color.textSecondary)
        }
        .help(link.relay ?? text)
    }

    private func host() {
        busy = true
        Task {
            if await p2p.hostRoom(titleID: titleID, game: name), let room = p2p.room {
                copy(room)
                play()
            }
            busy = false
        }
    }

    private func join() { join(link) }

    private func join(_ text: String) {
        busy = true
        Task {
            if await p2p.joinRoom(text, titleID: titleID) {
                link = ""
                play()
            }
            busy = false
        }
    }

    private func copy(_ room: OnlineRoom) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(room.link, forType: .string)
        CopyFeedback.shared.flash("rooms.copy")
    }
}

package enum OnlineLinkHandler {
    @MainActor package static func open(_ urls: [URL]) {
        for url in urls { OnlineLinks.open(url) }
    }

    @MainActor package static func play(_ start: @escaping (String) -> Void) {
        OnlineLinks.play = start
    }

    @MainActor package static func refresh(_ start: @escaping (String) -> Void) {
        OnlineLinks.refresh = start
    }
}
