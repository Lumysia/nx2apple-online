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
    @State private var browsing: RoomsSource?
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
                PlayTogetherPanel(titleID: titleID, name: name, version: version, p2p: p2p, play: { open = false; play() }, browse: browse)
            }
            .sheet(isPresented: Binding(get: { browsing != nil }, set: { if !$0 { browsing = nil } })) {
                if let source = browsing {
                    RoomsSheet(p2p: p2p, source: source, titleID: titleID, version: LobbyVersion.usable(version),
                               joined: { browsing = nil; play() }, close: { browsing = nil })
                        .environmentObject(loc)
                        .environmentObject(pad)
                }
            }
            .onChange(of: browsing) { value in pad.scope = value == nil ? "main" : "publicrooms" }
            .onReceive(PlayRequests.shared.$titleID) { asked in
                guard asked == titleID.uppercased() else { return }
                PlayRequests.shared.answered()
                open = true
            }
    }

    private func browse(_ source: RoomsSource) {
        open = false
        browsing = source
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
    let browse: (RoomsSource) -> Void

    @MainActor package init(titleID: String, name: String, version: String? = nil, p2p: P2PFriends = .shared, play: @escaping () -> Void,
                            browse: @escaping (RoomsSource) -> Void) {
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
            Text(loc.t("online.rooms.play")).font(DS.Font.headline)
            switch PlayTogetherStep.of(p2p, titleID: titleID) {
            case .inRoom(let room):
                current(room)
            case .offline:
                Text(loc.t("profiles.offline.rooms")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                pair {
                    Button(action: goOnline) { wideLabel(loc.t("profiles.goOnline"), "wifi") }
                        .padTarget("rooms.goOnline", scope: "main", activate: goOnline)
                    playOffline
                }
            case .needsPlayer:
                Text(loc.t("rooms.needsPlayer")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                pair {
                    Button { NotificationCenter.default.post(name: .openFriendsTab, object: nil) } label: { wideLabel(loc.t("rooms.createPlayer"), "person.crop.circle.badge.plus") }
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
        Button(action: play) { wideLabel(loc.t("online.playOffline"), "wifi.slash") }
            .padTarget("rooms.playOffline", scope: "main", activate: play)
    }

    private func wideLabel(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol).frame(maxWidth: .infinity)
    }

    private func pair<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ViewThatFits(in: .horizontal) {
            EqualPair(spacing: DS.Space.s) { content() }
            VStack(spacing: DS.Space.s) { content() }
        }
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
            ForEach(PlayPanelPart.allCases, id: \.self) { part in
                if part != PlayPanelPart.allCases.first { Divider().padding(.vertical, DS.Space.xs) }
                switch part {
                case .start: ways
                case .rooms: RoomsEntry(p2p: p2p, titleID: titleID, version: version, browse: browse)
                case .joinByLink: joinByLink
                }
            }
        }
    }

    @ViewBuilder private var ways: some View {
        if opening {
            OpenRoomForm(p2p: p2p, titleID: titleID, name: name, version: version, cancel: { opening = false }, opened: opened)
                .transition(.opacity)
        } else {
            pair { startButtons }
        }
    }

    @ViewBuilder private var startButtons: some View {
        Button { opening = true } label: { StartLabel(title: loc.t("online.rooms.title"), symbol: "person.2.fill") }
            .buttonStyle(LauncherActionButtonStyle())
            .disabled(p2p.roomBusy)
            .padTarget("rooms.open", scope: "main", enabled: !p2p.roomBusy) { opening = true }
        Button(action: play) { StartLabel(title: loc.t("online.playOffline"), symbol: "wifi.slash") }
            .buttonStyle(LauncherSecondaryButtonStyle(height: LauncherHeroAction.height))
            .padTarget("rooms.playOffline", scope: "main", activate: play)
    }

    private var joinByLink: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: DS.Space.s) {
                OnlineField(placeholder: "nx2a-online://room/…", text: $link, label: loc.t("online.rooms.join"), onSubmit: join)
                Button(loc.t("online.rooms.joinButton"), action: join)
                    .disabled(p2p.roomBusy || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padTarget("rooms.join", scope: "main", enabled: !p2p.roomBusy, activate: join)
            }
            Text(loc.t("online.rooms.joinNote")).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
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
                    .buttonStyle(DSDestructiveButtonStyle())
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
                            if let device = p2p.ownDevice(of: member) {
                                DeviceRingPreview(ring: device.color, size: 28)
                            } else {
                                FriendAvatar(url: p2p.picture(of: known?.avatar), name: member.name, color: known?.color ?? Look.color(forKey: member.person),
                                             emoji: known.map(\.avatarEmoji) ?? AvatarAnimals.look.emoji(Look.animal(forKey: member.person)),
                                             status: member.connected ? .online : .offline, size: 28)
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                Text(member.name.isEmpty ? "…" : member.name).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                                if let device = p2p.ownDevice(of: member) {
                                    Text(device.this ? loc.t("online.rooms.thisMac") : device.label)
                                        .font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                                }
                            }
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
        case .good: DS.Color.statusSuccess
        case .ok: DS.Color.statusWarning
        case .poor: DS.Color.statusError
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
            label(color: DS.Color.statusSuccess, text: loc.t("online.rooms.version.same"), help: loc.t("online.rooms.version.same"))
        case .different(let theirs, let mine):
            label(color: DS.Color.statusWarning, text: String(format: loc.t("online.rooms.version.differs"), theirs, mine),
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

private struct StartLabel: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: LauncherHeroAction.iconSpacing) {
            Image(systemName: symbol).frame(width: LauncherHeroAction.iconSlot)
            Text(title)
        }
        .font(.manrope(16, .semibold))
        .padding(.horizontal, DS.Space.l)
        .frame(maxWidth: .infinity, minHeight: LauncherHeroAction.height, maxHeight: LauncherHeroAction.height)
    }
}

private struct EqualPair: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let gaps = spacing * CGFloat(max(0, subviews.count - 1))
        let natural = (subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0) * CGFloat(subviews.count) + gaps
        let width = proposal.width.map { $0.isFinite ? $0 : natural } ?? natural
        let cell = (width - gaps) / CGFloat(max(1, subviews.count))
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = CGFloat(max(1, subviews.count))
        let cell = (bounds.width - spacing * (count - 1)) / count
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (cell + spacing), y: bounds.minY),
                          proposal: ProposedViewSize(width: cell, height: bounds.height))
        }
    }
}
