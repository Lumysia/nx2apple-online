import OnlineKit
import SwiftUI

struct FriendsSettingsSection: View {
    @ObservedObject private var friends = OnlineFriends.shared
    @ObservedObject private var p2p = P2PFriends.shared
    @State private var showsFriends = false
    @State private var checkingNetwork = false
    @State private var editingRelays = false

    var body: some View {
        Section {
            Button { showsFriends = true } label: {
                Label(ShellStrings.text("Friends"), systemImage: "person.2").labelStyle(SettingsRowLabelStyle())
            }
            .badge(friends.list.requests.count + p2p.unreadMessages)
            .accessibilityIdentifier("shellSettings.online.friends")
            .shellTarget("shs.online.friends") { showsFriends = true }
            .sheet(isPresented: $showsFriends) { OnlineFriendsView() }
            Button { checkingNetwork = true } label: {
                Label(ShellStrings.text("Network check"), systemImage: "network").labelStyle(SettingsRowLabelStyle())
            }
            .accessibilityIdentifier("shellSettings.online.network")
            .shellTarget("shs.online.network") { checkingNetwork = true }
            .sheet(isPresented: $checkingNetwork) { NetworkCheckView() }
            Button { editingRelays = true } label: {
                Label(ShellStrings.text("Relays"), systemImage: "point.3.connected.trianglepath.dotted").labelStyle(SettingsRowLabelStyle())
            }
            .accessibilityIdentifier("shellSettings.online.relays")
            .shellTarget("shs.online.relays") { editingRelays = true }
            .sheet(isPresented: $editingRelays) { OnlineRelaysView() }
        } header: {
            Text(ShellStrings.text("Online play"))
        }
    }
}

struct FriendsToolbarLabel: View {
    @ObservedObject private var friends = OnlineFriends.shared
    @ObservedObject private var p2p = P2PFriends.shared

    var body: some View {
        let count = friends.list.requests.count + p2p.unreadMessages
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
        if let room = p2p.room, room.titleID == titleID.uppercased(), room.isPublic {
            EmptyView()
        } else if let room = p2p.room, room.titleID == titleID.uppercased(), room.hosting {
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
    @State private var busy = false
    @State private var opening = false
    @State private var showing: OnlinePlayer?
    @State private var endingOnline = false

    var body: some View {
        if let room = p2p.room, room.titleID == titleID.uppercased() {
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
                if room.members.isEmpty {
                    Text(ShellStrings.text("Waiting for friends to join…")).font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(room.everyone) { member in
                    let mine = room.isMe(member)
                    Button { if !mine { showing = p2p.player(for: member) } } label: {
                        HStack(spacing: 10) {
                            FriendPicture(player: p2p.player(for: member), friends: .shared, size: 28)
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
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(mine ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .opacity(member.connected ? 1 : 0.6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("room.member.\(member.slot)")
                }
                RoomChat(room: room, p2p: p2p)
                if room.hosting, !room.isPublic {
                    Text(verbatim: room.code).font(.body.monospaced())
                    HStack {
                        if let url = URL(string: room.link) {
                            ShareLink(item: url) { Label(ShellStrings.text("Share link"), systemImage: "square.and.arrow.up") }
                                .buttonStyle(.borderedProminent).accessibilityIdentifier("room.share")
                        }
                        CopyButton(id: "room.copy", title: ShellStrings.text("Copy link"), copiedTitle: ShellStrings.text("Copied")) { copy(room) }
                            .buttonStyle(.bordered).accessibilityIdentifier("room.copy")
                    }
                }
                HStack {
                    if let play {
                        Button(ShellStrings.text("Play"), action: play).buttonStyle(.bordered).accessibilityIdentifier("room.play")
                    }
                    Spacer()
                    Button(room.hosting ? ShellStrings.text("Close room") : ShellStrings.text("Leave room"), role: .destructive) {
                        if p2p.gameOnlineInRoom { endingOnline = true } else { p2p.leaveRoom() }
                    }
                    .buttonStyle(.bordered).accessibilityIdentifier("room.leave")
                    .confirmationDialog(ShellStrings.text("A game is playing online in this room"), isPresented: $endingOnline, titleVisibility: .visible) {
                        Button(room.hosting ? ShellStrings.text("Close room") : ShellStrings.text("Leave room"), role: .destructive) { p2p.leaveRoom() }
                    } message: {
                        Text(ShellStrings.text("Its online play ends now and the game shows a connection error. Finish the online match in the game first."))
                    }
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
        } else if p2p.phase == .needsSetup {
            Text(ShellStrings.text("Create your player in Friends first, then open a room here.")).font(.footnote).foregroundStyle(.secondary)
        } else {
            ForEach(p2p.roomOffers(titleID: titleID)) { offer in
                HStack {
                    Text(offer.ownDevice ? ShellStrings.text("Your \(offer.host) is hosting this game.") : ShellStrings.text("\(offer.host) is hosting this game."))
                    Spacer()
                    Button(ShellStrings.text("Join")) { join(offer.link) }.buttonStyle(.borderedProminent).disabled(busy)
                        .accessibilityIdentifier("room.offer")
                }
            }
            if opening {
                OpenRoomForm(titleID: titleID, name: name, version: version, cancel: { opening = false }, opened: opened)
            } else {
                Button(ShellStrings.text("Open a room")) { opening = true }.disabled(busy).accessibilityIdentifier("room.open")
                    .task { await p2p.open() }
            }
            HStack {
                TextField(ShellStrings.text("Paste a room link or code"), text: $link).onSubmit(join).accessibilityIdentifier("room.link")
                Button(ShellStrings.text("Join and play"), action: join).disabled(busy || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("room.join")
            }
            if let notice = p2p.notice {
                Text(notice.text).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func opened(_ room: OnlineRoom) {
        opening = false
        if !room.isPublic { copy(room) }
        play?()
    }

    private func join() { join(link) }

    private func join(_ text: String) {
        busy = true
        Task {
            if await p2p.joinRoom(text, titleID: titleID) {
                link = ""
                play?()
            }
            busy = false
        }
    }

    private func copy(_ room: OnlineRoom) {
        #if os(iOS)
        UIPasteboard.general.string = room.link
        #endif
        CopyFeedback.shared.flash("room.copy")
    }
}

extension OnlineNotice {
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
        case .friends(let reason): return reason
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

/// A member's link to the host: round trip, direct or through a relay (and where), with a quality dot.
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

struct RoomChat: View {
    let room: OnlineRoom
    @ObservedObject var p2p: P2PFriends
    @State private var draft = ""
    @State private var saying = false
    @State private var failed = false

    private var tooLong: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).utf8.count > P2PFriends.roomLineLimit }
    private var canSay: Bool { !saying && !tooLong && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !room.lines.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(room.lines) { line in
                                let mine = line.slot == room.me?.slot
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(mine ? ShellStrings.text("You") : (line.name.isEmpty ? "…" : line.name))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(mine ? ShellPalette.cream : Color.secondary)
                                        .lineLimit(1)
                                    Text(verbatim: line.text)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: room.lines.last?.id) { _, id in
                        guard let id else { return }
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .bottom) }
                    }
                }
            }
            HStack(spacing: 8) {
                TextField(ShellStrings.text("Say something to the room"), text: $draft)
                    .submitLabel(.send)
                    .onSubmit(say)
                    .accessibilityIdentifier("room.say")
                Button(action: say) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 24))
                        .symbolRenderingMode(.palette).foregroundStyle(.black, ShellPalette.cream)
                }
                .buttonStyle(.borderless)
                .disabled(!canSay)
                .opacity(canSay ? 1 : 0.4)
                .accessibilityLabel(ShellStrings.text("Send"))
                .accessibilityIdentifier("room.say.send")
            }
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
