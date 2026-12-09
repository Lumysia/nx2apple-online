import BurrowKit
import BurrowModel
import OnlineKit
import SwiftUI

struct FriendsToolbarLabel: View {
    @ObservedObject private var friends = OnlineFriends.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @ObservedObject private var seen = RoomChatSeen.shared

    var body: some View {
        let count = p2p.attentionCount(seen)
        Label(ShellStrings.text("Friends"), systemImage: "person.2")
            .overlay(alignment: .topTrailing) { CountBadge(count: count).offset(x: 8, y: -6) }
            .accessibilityValue(count > 0 ? String(count) : "")
            .task {
                guard NSClassFromString("XCTestCase") == nil else { return }
                await friends.p2p.open()
            }
    }
}

struct RoomGameSection: View {
    let titleID: String
    var name = ""
    let native: Bool
    var version: String?
    var play: (() -> Void)?

    var body: some View {
        if native {
            Section { RoomControls(titleID: titleID, name: name, version: version, play: play) } header: { Text(ShellStrings.text("Play together")) } footer: { RoomFooter(titleID: titleID) }
        } else {
            SettingsGroup(title: ShellStrings.text("Play together")) { RoomControls(titleID: titleID, name: name, version: version, play: play) }
        }
    }
}

struct RoomFooter: View {
    let titleID: String
    @ObservedObject var p2p: P2PFriends = .shared

    var body: some View {
        if let room = p2p.room(for: titleID), room.isPublic {
            EmptyView()
        } else if let room = p2p.room(for: titleID), room.hosting {
            Text(ShellStrings.text("Friends tap the link, or Join on your row in their friends list."))
        } else {
            Text(ShellStrings.text("Open a room and send the link: friends tap it to play with you."))
        }
    }
}

struct RoomControls: View {
    let titleID: String
    var name = ""
    var version: String?
    var play: (() -> Void)?
    @ObservedObject var p2p: P2PFriends = .shared
    @State private var link = ""
    @State private var opening = false
    @State private var showing: Person?

    var body: some View {
        controls.onChange(of: p2p.room?.code) { _, _ in opening = false }
    }

    @ViewBuilder private var controls: some View {
        if let room = p2p.room(for: titleID) {
            VStack(alignment: .leading, spacing: 10) {
                if room.isPublic {
                    HStack(spacing: 6) {
                        RoomBadge(text: ShellStrings.text("Public room"))
                        Text(room.hosting ? ShellStrings.text("Your room is listed. Players of this game can join until it is full.")
                                          : ShellStrings.text("You are in a public room. Start the game to play with everyone in it."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if p2p.notice == .roomBack {
                    Text(ShellStrings.text("Your room opened again after the app closed. Close it here when you are done.")).font(.footnote).foregroundStyle(.secondary)
                }
                if let until = room.hostAwayUntil {
                    HStack(spacing: 6) {
                        Image(systemName: "hourglass")
                        Text(ShellStrings.text("Host away, waiting"))
                        Text(timerInterval: Date()...max(until, Date()), countsDown: true).monospacedDigit()
                    }
                    .font(.footnote).foregroundStyle(.orange)
                    .accessibilityIdentifier("room.hostAway")
                }
                if room.members.isEmpty {
                    Text(ShellStrings.text("Waiting for friends to join…")).font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(room.everyone) { member in
                    let mine = room.isMe(member)
                    Button { if !mine { showing = p2p.person(for: member) } } label: {
                        HStack(spacing: 10) {
                            FriendPicture(player: p2p.person(for: member), friends: .shared, size: 28)
                            Text(member.name.isEmpty ? "…" : member.name).lineLimit(1)
                            if member.host { RoomBadge(text: ShellStrings.text("Host")) }
                            if mine { RoomBadge(text: ShellStrings.text("You")) }
                            Spacer()
                            if !member.connected {
                                Text(ShellStrings.text("Reconnecting…")).font(.footnote).foregroundStyle(.secondary)
                            } else if let link = member.link {
                                RoomLinkLabel(link: link)
                            }
                        }
                        .padding(.vertical, 2)
                        .opacity(member.connected ? 1 : 0.6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("room.member.\(member.slot)")
                    .shellTarget("onl.room.member.\(member.slot)", enabled: !mine) { showing = p2p.person(for: member) }
                }
                RoomChatRow(room: room)
                if room.hosting, !room.isPublic {
                    Text(verbatim: room.code).font(.body.monospaced())
                    HStack {
                        if let url = URL(string: room.link) {
                            ShareLink(item: url) { Label(ShellStrings.text("Share link"), systemImage: "square.and.arrow.up") }
                                .onlinePrimaryButton().accessibilityIdentifier("room.share")
                        }
                        CopyButton(id: "room.copy", title: ShellStrings.text("Copy link"), copiedTitle: ShellStrings.text("Copied")) { copy(room) }
                            .buttonStyle(.bordered).accessibilityIdentifier("room.copy")
                            .shellTarget("onl.room.copy", radius: ShellFocusTarget.capsule) { copy(room) }
                    }
                }
                HStack {
                    if let play {
                        Button(ShellStrings.text("Play"), action: play).buttonStyle(.bordered).accessibilityIdentifier("room.play")
                            .shellTarget("onl.room.play", radius: ShellFocusTarget.capsule, action: play)
                    }
                    Spacer()
                    RoomLeaveButton(room: room, p2p: p2p)
                }
            }
            .sheet(item: $showing) { player in
                NavigationStack {
                    FriendProfileView(friend: player)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(ShellStrings.text("Done")) { showing = nil }
                                    .shellTarget("onl.room.profile.done", radius: ShellFocusTarget.capsule) { showing = nil }
                            }
                        }
                }
                .onlineSheet("onl.room.profile.done", back: { showing = nil })
            }
        } else if p2p.offline {
            Text(ShellStrings.text("This profile plays offline. Go online to play in rooms.")).font(.footnote).foregroundStyle(.secondary)
            Button(ShellStrings.text("Go online")) {
                let profiles = OnlineProfiles.shared
                let id = profiles.current
                Task { await profiles.goOnline(id) }
            }
            .accessibilityIdentifier("room.goOnline")
            .shellTarget("onl.room.goOnline") {
                let profiles = OnlineProfiles.shared
                let id = profiles.current
                Task { await profiles.goOnline(id) }
            }
        } else if p2p.phase == .needsSetup {
            Text(ShellStrings.text("Create your player in Friends first, then open a room here.")).font(.footnote).foregroundStyle(.secondary)
        } else {
            if let ended = p2p.endedRoomTitle, OnlineTitles.playTogether(ended, titleID) {
                Text(ShellStrings.text("The room ended while the host was away.")).font(.footnote).foregroundStyle(.secondary)
                Button(ShellStrings.text("Open a new room"), action: reopen).onlinePrimaryButton().disabled(p2p.roomBusy)
                    .accessibilityIdentifier("room.reopen")
                    .shellTarget("onl.room.reopen", enabled: !p2p.roomBusy, radius: ShellFocusTarget.capsule, action: reopen)
            }
            ForEach(p2p.roomOffers(titleID: titleID)) { offer in
                HStack {
                    Text(offer.ownDevice ? ShellStrings.text("Your \(offer.host) is hosting this game.") : ShellStrings.text("\(offer.host) is hosting this game."))
                    Spacer()
                    if let compat = offer.compat, !offer.joinable {
                        Text(compat.text(with: offer.host)).font(.footnote).foregroundStyle(.orange).accessibilityIdentifier("room.offer.update")
                    } else {
                        Button(ShellStrings.text("Join")) { join(offer.link) }.onlinePrimaryButton().disabled(p2p.roomBusy)
                            .accessibilityIdentifier("room.offer")
                            .shellTarget("onl.room.offer.\(offer.id)", enabled: !p2p.roomBusy, radius: ShellFocusTarget.capsule) { join(offer.link) }
                    }
                }
            }
            if opening {
                OpenRoomForm(titleID: titleID, name: name, version: version, cancel: { opening = false }, opened: opened)
            } else {
                Button(ShellStrings.text("Open a room")) { opening = true }.disabled(p2p.roomBusy).accessibilityIdentifier("room.open")
                    .shellTarget("onl.room.open", enabled: !p2p.roomBusy) { opening = true }
                    .task { await p2p.open() }
            }
            HStack {
                TextField(ShellStrings.text("Paste a room link or code"), text: $link).onSubmit(join).accessibilityIdentifier("room.link")
                Button(ShellStrings.text("Join and play"), action: join).disabled(p2p.roomBusy || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("room.join")
                    .shellTarget("onl.room.join", enabled: !p2p.roomBusy && !link.trimmingCharacters(in: .whitespaces).isEmpty, radius: ShellFocusTarget.capsule, action: join)
            }
            if let notice = p2p.notice, notice != .roomClosed || p2p.endedRoomTitle == nil {
                Text(notice.text).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func reopen() { Task { _ = await p2p.reopenEndedRoom() } }

    private func opened(_ room: OnlineRoom) {
        opening = false
        if !room.isPublic { copy(room) }
        if let play { play() } else { OnlineLinks.playRoom(room) }
    }

    private func join() { join(link) }

    private func join(_ text: String) {
        Task {
            if await p2p.joinRoom(text, titleID: titleID) {
                link = ""
                play?()
            }
        }
    }

    private func copy(_ room: OnlineRoom) {
        #if os(iOS)
        UIPasteboard.general.string = room.link
        #endif
        CopyFeedback.shared.flash("room.copy")
    }
}

extension Notice {
    var text: String {
        switch self {
        case .notAnInvite: return ShellStrings.text("This is not an invite link. Ask your friend for theirs.")
        case .ownInvite: return ShellStrings.text("This is your own friend code.")
        case .codeNotFound: return ShellStrings.text("No player has this friend code. Check it and try again.")
        case .notACode: return ShellStrings.text("This is not a friend code. A friend code has 16 letters and digits.")
        case .alreadyFriends: return ShellStrings.text("You are already friends.")
        case .unreachable: return ShellStrings.text("Other players cannot be reached right now. Check the connection.")
        case .noRoom: return ShellStrings.text("No room with this link is open right now. Ask the host for a new one.")
        case .roomClosed: return ShellStrings.text("The host closed the room.")
        case .needsPlayer: return ShellStrings.text("Make your player first. As soon as it is ready you join the room and the game starts.")
        case .roomBack: return ShellStrings.text("Your room opened again after the app closed. Close it here when you are done.")
        case .theyNeedUpdate: return ShellStrings.text("The other player's app needs an update. You both need the latest version.")
        case .weNeedUpdate: return ShellStrings.text("This app needs an update to play with them. You both need the latest version.")
        default: return reason ?? kind
        }
    }
}

private struct RoomBadge: View {
    let text: String

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 1).overlay(Capsule().stroke(.secondary.opacity(0.5)))
    }
}

private struct RoomLinkLabel: View {
    let link: RoomLink

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch link.quality {
        case .good: .green
        case .ok: .yellow
        case .poor: .red
        }
    }

    private var text: String {
        let ms = String(link.milliseconds)
        if link.direct { return ShellStrings.text("\(ms) ms · direct") }
        if let region = link.regionLabel { return ShellStrings.text("\(ms) ms · relay \(region)") }
        return ShellStrings.text("\(ms) ms · relay")
    }
}

struct RoomSayField: View {
    let room: OnlineRoom
    @ObservedObject var p2p: P2PFriends
    @State private var draft = ""
    @State private var saying = false
    @State private var failed = false

    private var tooLong: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).utf8.count > P2PFriends.roomLineLimit }
    private var canSay: Bool { !saying && !tooLong && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField(ShellStrings.text("Say something to the room"), text: $draft)
                    .submitLabel(.send)
                    .onSubmit(say)
                    .accessibilityIdentifier("room.say")
                Button(action: say) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 28))
                        .symbolRenderingMode(.palette).foregroundStyle(.black, ShellPalette.cream)
                }
                .buttonStyle(.plain)
                .disabled(!canSay)
                .opacity(canSay ? 1 : 0.4)
                .accessibilityLabel(ShellStrings.text("Send"))
                .accessibilityIdentifier("room.say.send")
                .shellTarget("onl.room.say", enabled: canSay, radius: ShellFocusTarget.capsule, action: say)
            }
            .padding(.leading, 14).padding(.trailing, 5).padding(.vertical, 5)
            .glassEffect(.regular.interactive(), in: .capsule)
            if tooLong || failed {
                Text(tooLong ? ShellStrings.text("That is too long for one line.") : (p2p.chatError ?? ShellStrings.text("Not delivered yet")))
                    .font(.footnote).foregroundStyle(ShellPalette.attention)
            }
        }
    }

    private func say() {
        guard canSay else { return }
        let text = draft
        saying = true
        failed = false
        Task {
            if await p2p.say(text) {
                if draft == text { draft = "" }
            } else {
                failed = true
            }
            saying = false
        }
    }
}

struct RoomLeaveButton: View {
    let room: OnlineRoom
    @ObservedObject var p2p: P2PFriends
    @State private var asking = false

    private var title: String { room.hosting ? ShellStrings.text("Close room") : ShellStrings.text("Leave room") }

    var body: some View {
        Button(title, role: .destructive, action: end)
            .buttonStyle(.bordered).accessibilityIdentifier("room.leave")
            .shellTarget("onl.room.leave", radius: ShellFocusTarget.capsule, action: end)
            .confirmationDialog(ShellStrings.text("The game is still running"), isPresented: $asking, titleVisibility: .visible) {
                Button(ShellStrings.text("Quit game"), role: .destructive) { p2p.leaveRoom(.quit) }
                    .accessibilityIdentifier("room.leave.quitGame")
                Button(ShellStrings.text("Keep playing offline")) { p2p.leaveRoom(.keepPlayingOffline) }
                    .accessibilityIdentifier("room.leave.keepOffline")
                Button(ShellStrings.text("Cancel"), role: .cancel) {}
            } message: {
                Text(ShellStrings.text("Leaving the room ends online play. Save first if the game asks you to, then quit it or keep playing offline."))
            }
    }

    private func end() {
        if p2p.gameInRoom == nil { p2p.leaveRoom() } else { asking = true }
    }
}

struct RestartInRoomSheet: View {
    @ObservedObject var p2p: P2PFriends

    var body: some View {
        NavigationStack {
            Form {
                Text(ShellStrings.text("Save in the game, then restart it in the room?"))
                Section {
                    Button(ShellStrings.text("Restart")) { p2p.restartGameInRoom() }
                        .accessibilityIdentifier("room.restart")
                        .shellTarget("onl.restart.now") { p2p.restartGameInRoom() }
                    Button(ShellStrings.text("Later")) { p2p.restartLater() }
                        .accessibilityIdentifier("room.restartLater")
                        .shellTarget("onl.restart.later") { p2p.restartLater() }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("This game was started offline"))
        }
        .onlineSheet("onl.restart.later", back: { p2p.restartLater() })
        .presentationDetents([.medium])
    }
}

extension View {
    func asksToRestartInRoom(_ p2p: P2PFriends) -> some View {
        sheet(isPresented: Binding(get: { p2p.gameToRestartInRoom != nil }, set: { if !$0 { p2p.restartLater() } })) {
            RestartInRoomSheet(p2p: p2p)
        }
    }
}
