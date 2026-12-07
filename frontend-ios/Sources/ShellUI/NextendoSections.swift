import NextendoKit
import SwiftUI

struct NextendoAccountSection: View {
    @ObservedObject private var session = NextendoSession.shared
    @ObservedObject private var friends = OnlineFriends.shared
    @State private var showsFriends = false
    var friendsRow = true

    var body: some View {
        Section {
            LabeledContent {
                if session.busy {
                    ProgressView()
                } else if session.signedIn {
                    Button(ShellStrings.text("Sign out"), role: .destructive) { Task { await session.signOut() } }
                        .accessibilityIdentifier("shellSettings.nextendo.signOut")
                        .shellTarget("shs.nextendo.signOut") { Task { await session.signOut() } }
                } else {
                    Button(ShellStrings.text("Sign in")) { signIn() }
                        .accessibilityIdentifier("shellSettings.nextendo.signIn")
                        .shellTarget("shs.nextendo.signIn", action: signIn)
                }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ShellStrings.text("\(server) account"))
                        Text(accountDetail).font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "globe")
                }
                .labelStyle(SettingsRowLabelStyle())
            }
            if friendsRow {
                Button { showsFriends = true } label: {
                    Label(ShellStrings.text("Friends"), systemImage: "person.2").labelStyle(SettingsRowLabelStyle())
                }
                .badge(friends.list.requests.count)
                .accessibilityIdentifier("shellSettings.nextendo.friends")
                .shellTarget("shs.nextendo.friends") { showsFriends = true }
                .sheet(isPresented: $showsFriends) { OnlineFriendsView() }
            }
        } header: {
            Text(ShellStrings.text("Online play"))
        } footer: {
            Text(session.notice.map { $0.text(server: server) } ?? ShellStrings.text("Plays games online through \(server), a community service with its own accounts. You sign in on \(server)'s own page, and the app never sees your password. The account needs a verified e-mail address and a linked Discord account."))
        }
    }

    private var accountDetail: String {
        if session.busy { return ShellStrings.text("Waiting for \(server)…") }
        guard let account = session.account else { return ShellStrings.text("Not signed in") }
        return account.name.isEmpty ? account.pid : account.name
    }

    private func signIn() { Task { await session.signIn(doneTitle: ShellStrings.text("Signed in to \(server). You can go back to the app.")) } }

    private var server: String { session.server.name }
}

struct FriendsToolbarLabel: View {
    @ObservedObject private var friends = OnlineFriends.shared

    var body: some View {
        let count = friends.list.requests.count
        Label(ShellStrings.text("Friends"), systemImage: "person.2")
            .overlay(alignment: .topTrailing) {
                if count > 0 {
                    Text(count > 9 ? "9+" : String(count))
                        .font(.caption2.bold()).monospacedDigit().foregroundStyle(.white)
                        .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16)
                        .background(Color.red, in: Capsule())
                        .offset(x: 8, y: -6)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityValue(count > 0 ? String(count) : "")
            .task {
                guard NSClassFromString("XCTestCase") == nil else { return }
                await friends.p2p.open()
                while !Task.isCancelled {
                    if friends.nextendo.session.signedIn { await friends.nextendo.reload() }
                    try? await Task.sleep(nanoseconds: 180_000_000_000)
                }
            }
    }
}

struct NextendoGameSection: View {
    let titleID: String
    var name = ""
    let native: Bool
    var play: (() -> Void)?
    @State private var on = false

    var body: some View {
        let toggle = Toggle(isOn: Binding(get: { on }, set: { value in
            NextendoSession.shared.games.set(titleID, value)
            on = value
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ShellStrings.text("Online play"))
                if let version = NextendoGames.tested[NextendoGames.key(titleID)] {
                    Text(ShellStrings.text("Tested online with version \(version)")).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(NativeCreamToggleStyle())
        .accessibilityIdentifier("set.nextendo.online")
        .shellTarget("set.nextendo.online") { on.toggle(); NextendoSession.shared.games.set(titleID, on) }
        .onAppear { on = NextendoSession.shared.games.isEnabled(titleID) }
        if native {
            Section { RoomControls(titleID: titleID, name: name, play: play) } header: { Text(ShellStrings.text("Play together")) } footer: { RoomFooter(titleID: titleID) }
            Section { toggle } header: { Text(verbatim: NextendoSession.shared.server.name) } footer: { Text(ShellStrings.text("A game plays online only when it is on here. Its other settings stay as they are.")) }
        } else {
            SettingsGroup(title: ShellStrings.text("Play together")) { RoomControls(titleID: titleID, name: name, play: play) }
            SettingsGroup(title: NextendoSession.shared.server.name) { toggle }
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
    var play: (() -> Void)?
    @ObservedObject var p2p: P2PFriends = .shared
    @State private var link = ""
    @State private var busy = false
    @State private var showing: OnlinePlayer?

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
                    Button(room.hosting ? ShellStrings.text("Close room") : ShellStrings.text("Leave room"), role: .destructive) { p2p.leaveRoom() }
                        .buttonStyle(.bordered).accessibilityIdentifier("room.leave")
                }
            }
            .sheet(item: $showing) { player in
                NavigationStack {
                    FriendProfileView(friend: player)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button(ShellStrings.text("Done")) { showing = nil } } }
                }
                .tint(ShellPalette.cream)
                .preferredColorScheme(.dark)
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
            Button(ShellStrings.text("Open a room"), action: open).disabled(busy).accessibilityIdentifier("room.open")
                .task { await p2p.open() }
            HStack {
                TextField(ShellStrings.text("Paste a room link or code"), text: $link).onSubmit(join).accessibilityIdentifier("room.link")
                Button(ShellStrings.text("Join and play"), action: join).disabled(busy || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("room.join")
            }
            if let notice = p2p.notice {
                Text(notice.text(server: NextendoSession.shared.server.name)).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func open() {
        busy = true
        Task {
            _ = await p2p.hostRoom(titleID: titleID, game: name)
            busy = false
        }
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

extension NextendoNotice {
    func text(server: String) -> String {
        switch self {
        case .noClientID: return ShellStrings.text("This build has no \(server) client ID. Name one as client_id in online-server.json.")
        case .signedOut: return ShellStrings.text("Sign in to \(server) to play online.")
        case .cancelled: return ShellStrings.text("Sign-in cancelled.")
        case .listener: return ShellStrings.text("The app could not receive the sign-in on this Mac or device. Try again.")
        case .expired: return ShellStrings.text("The sign-in has expired. Sign in again.")
        case .scope: return ShellStrings.text("\(server) refused the game token. Sign in again.")
        case .network: return ShellStrings.text("\(server) cannot be reached. Check the connection.")
        case .http(let what): return ShellStrings.text("\(server) answered with an error (\(what)).")
        case .refused(let what): return ShellStrings.text("\(server) refused the sign-in (\(what)).")
        case .serverFile: return ShellStrings.text("online-server.json does not read, so the app uses \(server).")
        case .notAllowed(.unverified): return ShellStrings.text("\(server) needs a verified e-mail address for online play.")
        case .notAllowed(.discordUnlinked): return ShellStrings.text("\(server) needs a linked Discord account for online play.")
        case .notAllowed(.suspended): return ShellStrings.text("This \(server) account is suspended.")
        case .notAllowed(.disabled): return ShellStrings.text("Online play is turned off for this \(server) account.")
        case .notAllowed(.elsewhere): return ShellStrings.text("This \(server) account is playing online somewhere else.")
        case .notAllowed(.unknown): return ShellStrings.text("\(server) does not allow online play for this account right now.")
        case .unknownFriendCode: return ShellStrings.text("No player has this friend code.")
        case .ownFriendCode: return ShellStrings.text("This is your own friend code.")
        case .friendListFull: return ShellStrings.text("A friend list is full: 300 friends at most.")
        case .friendsScope: return ShellStrings.text("Sign out and sign in again to let the app see your friends.")
        case .notAnInvite: return ShellStrings.text("This is not an invite link. Ask your friend for theirs, or sign in to \(server) to add them by friend code.")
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
