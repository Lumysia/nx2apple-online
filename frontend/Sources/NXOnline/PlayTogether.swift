import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import BurrowKit
import BurrowModel
import OnlineKit

package struct PlayTogether<Label: View>: View {
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var seen = RoomChatSeen.shared
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus
    @State private var open = false
    @State private var browsing = false
    private let titleID: String
    private let name: String
    private let version: String?
    private let idleTitle: String?
    private let play: () -> Void
    private let label: (String, @escaping () -> Void) -> Label

    @MainActor package init(titleID: String, name: String, version: String? = nil, idleTitle: String? = nil, p2p: P2PFriends = .shared,
                 play: @escaping () -> Void, @ViewBuilder label: @escaping (String, @escaping () -> Void) -> Label) {
        self.titleID = titleID
        self.name = name
        self.version = version
        self.idleTitle = idleTitle
        self.p2p = p2p
        self.play = play
        self.label = label
    }

    private var title: String {
        guard let room = p2p.room(for: titleID) else { return idleTitle ?? loc.t("online.rooms.title") }
        return String(format: loc.t("online.rooms.inRoom"), String(room.everyone.count))
    }

    package var body: some View {
        label(title) { open = true }
            .overlay(alignment: .topTrailing) {
                if !open, let room = p2p.room(for: titleID), seen.unread(room) {
                    Circle().fill(DS.Color.accent).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(DS.Color.background, lineWidth: 1.5))
                        .offset(x: -2, y: 2)
                        .allowsHitTesting(false)
                        .accessibilityLabel(loc.t("online.rooms.chat.unread"))
                }
            }
            .popover(isPresented: $open, attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) {
                PlayTogetherPanel(titleID: titleID, name: name, version: version, p2p: p2p, play: play, browse: browse)
            }
            .sheet(isPresented: $browsing) {
                if let version = LobbyVersion.usable(version) {
                    PublicRoomsSheet(p2p: p2p, titleID: titleID, version: version, joined: { browsing = false; play() }, close: { browsing = false })
                        .environmentObject(loc)
                        .environmentObject(pad)
                }
            }
            .onChange(of: browsing) { value in pad.scope = value ? "publicrooms" : "main" }
            .onReceive(PlayRequests.shared.$titleID) { asked in
                guard asked == titleID.uppercased() else { return }
                PlayRequests.shared.answered()
                open = true
            }
    }

    private func browse() {
        open = false
        browsing = true
    }
}

package struct PlayTogetherPanel: View {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var link = ""
    @State private var opening = false
    @State private var endingOnline = false
    @State private var height: CGFloat?

    static let maxHeight: CGFloat = 600
    let titleID: String
    let name: String
    let version: String?
    let play: () -> Void
    let browse: () -> Void

    @MainActor package init(titleID: String, name: String, version: String? = nil, p2p: P2PFriends = .shared, play: @escaping () -> Void,
                            browse: @escaping () -> Void) {
        self.titleID = titleID
        self.name = name
        self.version = LobbyVersion.usable(version)
        self.p2p = p2p
        self.play = play
        self.browse = browse
    }

    package var body: some View {
        Group {
            if let height {
                ScrollView { measured }.frame(width: 360, height: min(height, Self.maxHeight))
            } else {
                measured.frame(width: 360).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onPreferenceChange(PanelHeight.self) { measured in
            guard let next = PanelSize.next(current: height, measured: measured) else { return }
            if next.animated {
                withAnimation(.easeOut(duration: DS.Motion.standard)) { height = next.height }
            } else {
                height = next.height
            }
        }
        .confirmationDialog(loc.t("online.rooms.gameRunning"), isPresented: $endingOnline) {
            Button(loc.t("online.rooms.quitGame"), role: .destructive) { p2p.leaveRoom(.quit) }
            Button(loc.t("online.rooms.keepOffline")) { p2p.leaveRoom(.keepPlayingOffline) }
        } message: {
            Text(loc.t("online.rooms.gameRunningNote"))
        }
        .task { await p2p.open() }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private var measured: some View {
        steps.padding(DS.Space.l)
            .background(GeometryReader { Color.clear.preference(key: PanelHeight.self, value: $0.size.height) })
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text(loc.t("online.rooms.title")).font(DS.Font.headline)
            switch PlayTogetherStep.of(p2p, titleID: titleID) {
            case .inRoom(let room):
                current(room)
            case .offline:
                Text(loc.t("profiles.offline.rooms")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Space.s) {
                    Button(loc.t("profiles.goOnline"), action: goOnline)
                        .padTarget("rooms.goOnline", scope: "main", activate: goOnline)
                    playOffline
                }
            case .needsPlayer:
                Text(loc.t("rooms.needsPlayer")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Space.s) {
                    Button(loc.t("rooms.createPlayer")) { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
                        .padTarget("rooms.friends", scope: "main") { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
                    playOffline
                }
            case .start:
                if let ended = p2p.endedRoomTitle, OnlineTitles.playTogether(ended, titleID) { endedRoom }
                start
            }
            if let notice = p2p.notice, notice == .noRoom || notice == .unreachable || (notice == .roomClosed && p2p.endedRoomTitle == nil) || notice == .roomBack {
                DSRowMessageView(.warning(loc.online(notice)))
            }
        }
        .animation(.easeInOut(duration: DS.Motion.standard), value: opening)
        .animation(.easeInOut(duration: DS.Motion.standard), value: p2p.room?.code)
        .onChange(of: p2p.room?.code) { _ in opening = false }
    }

    private var playOffline: some View {
        Button(loc.t("online.playOffline"), action: play)
            .padTarget("rooms.playOffline", scope: "main", activate: play)
    }

    private func leave() {
        if p2p.gameInRoom != nil { endingOnline = true } else { p2p.leaveRoom() }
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
                    VStack(alignment: .leading, spacing: DS.Space.xxs) {
                        Text(String(format: loc.t(offer.ownDevice ? "online.rooms.deviceHosting" : "online.rooms.friendHosting"), offer.host))
                            .font(DS.Font.callout).foregroundStyle(DS.Color.textPrimary).fixedSize(horizontal: false, vertical: true)
                        RoomVersionLabel(match: OnlineLibrary.versionMatch(titleID: titleID, theirs: offer.version))
                    }
                    Spacer(minLength: DS.Space.s)
                    if let compat = offer.compat, !offer.joinable {
                        Text(loc.update(compat, with: offer.host)).font(DS.Font.footnote).foregroundStyle(DS.Color.statusWarning)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Button(loc.t("online.rooms.friendJoin")) { join(offer.link) }
                            .disabled(p2p.roomBusy)
                            .padTarget("rooms.offer.\(offer.link)", scope: "main", enabled: !p2p.roomBusy) { join(offer.link) }
                    }
                }
            }
            if p2p.roomOffers(titleID: titleID).contains(where: {
                if case .different = OnlineLibrary.versionMatch(titleID: titleID, theirs: $0.version) { true } else { false }
            }) {
                Text(loc.t("online.rooms.version.joinNote")).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if opening {
                OpenRoomForm(p2p: p2p, titleID: titleID, name: name, version: version, cancel: { opening = false }, opened: opened)
                    .transition(.opacity)
            } else {
                Button { opening = true } label: { LauncherHeroActionLabel(title: loc.t("online.rooms.open"), symbol: "person.2.fill") }
                    .buttonStyle(LauncherActionButtonStyle())
                    .disabled(p2p.roomBusy)
                    .padTarget("rooms.open", scope: "main", enabled: !p2p.roomBusy) { opening = true }
            }
            Divider().padding(.vertical, DS.Space.xs)
            Text(loc.t("online.rooms.joinNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s) {
                OnlineField(placeholder: "nx2a-online://room/…", text: $link, label: loc.t("online.rooms.join"), onSubmit: join)
                Button(loc.t("online.rooms.joinButton"), action: join)
                    .disabled(p2p.roomBusy || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padTarget("rooms.join", scope: "main", enabled: !p2p.roomBusy, activate: join)
            }
            Divider().padding(.vertical, DS.Space.xs)
            PublicRoomsEntry(version: version, browse: browse)
        }
    }

    private func current(_ room: OnlineRoom) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            if room.isPublic {
                HStack(spacing: DS.Space.xs) {
                    badge(loc.t("online.lobby.public"))
                    Text(loc.t(room.hosting ? "online.lobby.hostingNote" : "online.lobby.joinedNote"))
                        .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(room.hosting ? loc.t("online.rooms.hostingNote") : loc.t("online.rooms.joinedNote"))
                    .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            members(room)
            RoomChatButton(room: room)
            if room.hosting && !room.isPublic {
                HStack(spacing: DS.Space.s) {
                    Text(room.code).font(DS.Font.body.monospaced()).textSelection(.enabled)
                    Spacer(minLength: DS.Space.s)
                    CopyButton(id: "rooms.copy", title: loc.t("online.rooms.copy"), copiedTitle: loc.t("online.friends.copied")) { copy(room) }
                        .padTarget("rooms.copy", scope: "main") { copy(room) }
                }
            }
            HStack(spacing: DS.Space.s) {
                Button(action: play) { LauncherHeroActionLabel(title: loc.t("online.rooms.play"), symbol: "play.fill") }
                    .buttonStyle(LauncherActionButtonStyle())
                    .padTarget("rooms.play", scope: "main", activate: play)
                Spacer(minLength: DS.Space.s)
                Button(room.hosting ? loc.t("online.rooms.close") : loc.t("online.rooms.leave"), action: leave)
                    .padTarget("rooms.leave", scope: "main", activate: leave)
            }
        }
    }

    private var endedRoom: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(loc.t("online.rooms.ended")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(loc.t("online.rooms.reopen"), action: reopen)
                .disabled(p2p.roomBusy)
                .padTarget("rooms.reopen", scope: "main", enabled: !p2p.roomBusy, activate: reopen)
        }
    }

    private func reopen() { Task { _ = await p2p.reopenEndedRoom() } }

    private func members(_ room: OnlineRoom) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            if let until = room.hostAwayUntil {
                HStack(spacing: DS.Space.xs) {
                    Image(systemName: "hourglass")
                    Text(loc.t("online.rooms.hostAway"))
                    Text(timerInterval: Date()...max(until, Date()), countsDown: true).monospacedDigit()
                }
                .font(DS.Font.callout).foregroundStyle(DS.Color.statusWarning)
            }
            if room.members.isEmpty {
                Text(loc.t("online.rooms.waiting")).font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary)
            }
            ForEach(room.everyone) { member in
                let mine = room.isMe(member)
                HStack(spacing: DS.Space.s) {
                    let known = p2p.person(member.person)
                    Button { OnlineNavigation.shared.openProfile(p2p.person(for: member)) } label: {
                        HStack(spacing: DS.Space.s) {
                            FriendAvatar(url: p2p.picture(of: known?.avatar), name: member.name, color: known?.color ?? Look.color(forKey: member.person),
                                         emoji: known.map(\.avatarEmoji) ?? AvatarAnimals.look.emoji(AvatarAnimals.look.preset(forKey: member.person)),
                                         status: member.connected ? .online : .offline, size: 28)
                            Text(member.name.isEmpty ? "…" : member.name).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).launcherHover(enabled: !mine)
                    .disabled(mine)
                    .help(mine ? "" : loc.t("friends.profile.open"))
                    .padTarget("rooms.member.\(member.slot)", scope: "main", enabled: !mine) { OnlineNavigation.shared.openProfile(p2p.person(for: member)) }
                    if member.host { badge(loc.t("online.rooms.hostBadge")) }
                    if mine { badge(loc.t("online.rooms.you")) }
                    Spacer(minLength: DS.Space.s)
                    if !member.connected {
                        Text(loc.t("online.rooms.reconnecting")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    } else if let link = member.link {
                        linkLabel(link)
                    }
                }
                .padding(.vertical, 2)
                .opacity(member.connected ? 1 : 0.6)
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
            .padding(.horizontal, DS.Space.xs).padding(.vertical, 1)
            .overlay(Capsule().stroke(DS.Color.textTertiary, lineWidth: 1))
    }

    private func linkLabel(_ link: RoomLink) -> some View {
        let ms = String(link.milliseconds)
        let text: String
        if link.direct {
            text = String(format: loc.t("online.rooms.linkDirect"), ms)
        } else if let region = link.regionLabel {
            text = String(format: loc.t("online.rooms.linkRelayRegion"), ms, region)
        } else {
            text = String(format: loc.t("online.rooms.linkRelay"), ms)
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

    private func opened(_ room: OnlineRoom) {
        opening = false
        if !room.isPublic { copy(room) }
        play()
    }

    private func join() { join(link) }

    private func join(_ text: String) {
        Task {
            if await p2p.joinRoom(text, titleID: titleID) {
                link = ""
                play()
            }
        }
    }

    private func copy(_ room: OnlineRoom) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(room.link, forType: .string)
        CopyFeedback.shared.flash("rooms.copy")
    }
}

enum PlayTogetherStep: Equatable {
    case inRoom(OnlineRoom)
    case offline
    case needsPlayer
    case start

    @MainActor static func of(_ p2p: P2PFriends, titleID: String) -> PlayTogetherStep {
        if let room = p2p.room(for: titleID) { return .inRoom(room) }
        if p2p.offline { return .offline }
        if p2p.phase == .needsSetup { return .needsPlayer }
        return .start
    }
}

enum PanelSize {
    static func next(current: CGFloat?, measured: CGFloat) -> (height: CGFloat, animated: Bool)? {
        guard measured > 0 else { return nil }
        guard let current else { return (measured, false) }
        return abs(measured - current) > 0.5 ? (measured, true) : nil
    }
}

private struct PanelHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct RoomVersionLabel: View {
    let match: OnlineLibrary.VersionMatch
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        switch match {
        case .same:
            label(color: .green, text: loc.t("online.rooms.version.same"), help: loc.t("online.rooms.version.same"))
        case .different(let theirs, let mine):
            label(color: .orange, text: String(format: loc.t("online.rooms.version.differs"), theirs, mine),
                  help: String(format: loc.t("online.rooms.version.differsLong"), theirs, mine))
        case .unknown:
            EmptyView()
        }
    }

    private func label(color: Color, text: String, help: String) -> some View {
        HStack(spacing: DS.Space.xxs) {
            Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(text).font(DS.Font.footnote.monospacedDigit()).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
        }
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(help)
    }
}
