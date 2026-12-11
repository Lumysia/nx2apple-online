import OnlineKit
import SwiftUI

enum LobbyVersion {
    static func usable(_ version: String?) -> String? {
        guard let version = version?.trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty, version.utf8.count <= 16,
              !(version.hasPrefix("v") && version.dropFirst().allSatisfy(\.isNumber)) else { return nil }
        return version
    }
}

struct RoomsEntrySection: View {
    let titleID: String
    let version: String?
    let joined: (OnlineRoom) -> Void
    @ObservedObject var p2p: P2PFriends = .shared

    var body: some View {
        if RoomControls.offersRooms(p2p, titleID: titleID) {
            Section {
                RoomsEntry(titleID: titleID, version: version, joined: joined)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }
        }
    }
}

struct RoomsEntry: View {
    let titleID: String
    let version: String?
    let joined: (OnlineRoom) -> Void
    @ObservedObject var p2p: P2PFriends = .shared
    @State private var browsing: RoomsSource?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { buttons }
                VStack(spacing: 10) { buttons }
            }
            if version == nil {
                Text(ShellStrings.text("Public rooms are off for this game because its version is unknown. Rooms with a link still work."))
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sheet(isPresented: Binding(get: { browsing != nil }, set: { if !$0 { browsing = nil } })) {
            if let source = browsing {
                RoomsSheet(source: source, titleID: titleID, version: version) { room in
                    browsing = nil
                    joined(room)
                }
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        button(ShellStrings.text("Friends' rooms"), "person.2", count: p2p.rooms(.friends, titleID: titleID).count, source: .friends, id: "friends")
        if version != nil {
            button(ShellStrings.text("Public rooms"), "globe", count: 0, source: .publicRooms, id: "public")
        }
    }

    private func button(_ title: String, _ symbol: String, count: Int, source: RoomsSource, id: String) -> some View {
        Button { browsing = source } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
                if count > 0 {
                    Text(verbatim: String(count))
                        .font(.caption.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(ShellPalette.cream.opacity(0.25), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, minHeight: 26)
        }
        .buttonStyle(.bordered)
        .tint(ShellPalette.cream)
        .controlSize(.large)
        .accessibilityLabel(count > 0 ? title + ", " + String(count) : title)
        .accessibilityIdentifier("rooms.\(id)")
        .shellTarget("onl.rooms.\(id)", radius: ShellFocusTarget.capsule) { browsing = source }
    }
}

struct RoomsSheet: View {
    let source: RoomsSource
    let titleID: String
    let version: String?
    let joined: (OnlineRoom) -> Void
    @ObservedObject var p2p: P2PFriends = .shared
    @State private var joining: String?
    @State private var failed = false

    private var rows: [RoomsRow] { p2p.rooms(source, titleID: titleID) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    stateLine
                    ForEach(rows) { room in row(room) }
                    if failed, let notice = p2p.notice {
                        Text(notice.text).font(.footnote).foregroundStyle(ShellPalette.attention)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(note)
                        if rows.contains(where: { if case .different = OnlineLibrary.versionMatch(titleID: titleID, theirs: $0.version) { true } else { false } }) {
                            Text(ShellStrings.text("Games on different versions may not connect."))
                        }
                    }
                }
            }
            .onlineForm()
            .onlineTitle(source == .publicRooms ? ShellStrings.text("Public rooms") : ShellStrings.text("Friends' rooms"))
            .toolbar {
                if source == .publicRooms {
                    ToolbarItem(placement: .primaryAction) {
                        Button { refresh() } label: { Label(ShellStrings.text("Refresh"), systemImage: "arrow.clockwise") }
                            .accessibilityIdentifier("rooms.refresh")
                            .shellTarget("onl.rooms.refresh", radius: ShellFocusTarget.capsule, action: refresh)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    OnlineSheetDoneButton(id: "onl.rooms.done").accessibilityIdentifier("rooms.done")
                }
            }
            .task(id: version) {
                guard source == .publicRooms, let version else { return }
                await p2p.watchLobby(titleID: titleID, version: version)
            }
            .onDisappear { if source == .publicRooms { p2p.stopWatchingLobby() } }
        }
        .onlineSheet("onl.rooms.done")
        .presentationDetents([.medium, .large])
    }

    private var note: String {
        switch source {
        case .publicRooms: ShellStrings.text("Rooms anyone playing version \(version ?? "") of this game can join.")
        case .friends: ShellStrings.text("Rooms your friends and your other devices host for this game.")
        }
    }

    @ViewBuilder private var stateLine: some View {
        switch source {
        case .friends:
            if rows.isEmpty {
                Text(ShellStrings.text("No friend has a room for this game right now.")).foregroundStyle(.secondary)
            }
        case .publicRooms:
            switch p2p.lobbySearch {
            case .off, .searching:
                HStack(spacing: 10) {
                    ProgressView()
                    Text(ShellStrings.text("Looking for rooms…")).foregroundStyle(.secondary)
                }
            case .found(let count):
                Text(ShellStrings.text("Rooms found: \(String(count))")).foregroundStyle(.secondary)
            case .nothingYet:
                Text(ShellStrings.text("Nothing found yet. New rooms show up here while this window is open.")).foregroundStyle(.secondary)
            }
        }
    }

    private func host(_ room: RoomsRow) -> String {
        if room.ownDevice { return ShellStrings.text("Your \(room.host) is hosting this game.") }
        return room.host.isEmpty ? ShellStrings.text("Someone") : room.host
    }

    private func row(_ room: RoomsRow) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(host(room)).lineLimit(1)
                if !room.game.isEmpty {
                    Text(room.game).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                if !room.note.isEmpty {
                    Text(room.note).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                RoomVersionLabel(match: OnlineLibrary.versionMatch(titleID: titleID, theirs: room.version))
            }
            Spacer(minLength: 8)
            if joining == room.id { ProgressView() }
            if let players = room.players, let places = room.places {
                Text(verbatim: "\(players)/\(places)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
            if let compat = room.compat, !room.joinable {
                Text(compat.text(with: room.host)).font(.footnote).foregroundStyle(.orange)
                    .accessibilityIdentifier("rooms.update.\(room.id)")
            } else {
                Button(room.full ? ShellStrings.text("Full") : ShellStrings.text("Join")) { join(room) }
                    .buttonStyle(.bordered)
                    .disabled(!room.joinable || joining != nil || p2p.roomBusy)
                    .accessibilityLabel(ShellStrings.text("Join \(room.host)'s room"))
                    .accessibilityIdentifier("rooms.join.\(room.id)")
                    .shellTarget("onl.rooms.join.\(room.id)", enabled: room.joinable && joining == nil && !p2p.roomBusy,
                                 radius: ShellFocusTarget.capsule) { join(room) }
            }
        }
    }

    private func refresh() { Task { await p2p.refreshLobby() } }

    private func join(_ room: RoomsRow) {
        guard joining == nil, room.joinable else { return }
        joining = room.id
        failed = false
        Task {
            if !(await p2p.join(room, titleID: titleID) { joined($0) }) { failed = true }
            joining = nil
        }
    }
}

struct RoomVersionLabel: View {
    let match: OnlineLibrary.VersionMatch

    var body: some View {
        switch match {
        case .same:
            label(.green, ShellStrings.text("Same version as yours"), ShellStrings.text("Same version as yours"))
        case .different(let theirs, let mine):
            label(.orange, ShellStrings.text("\(theirs) · you \(mine)"), ShellStrings.text("Their version is \(theirs), yours is \(mine)."))
        case .unknown:
            EmptyView()
        }
    }

    private func label(_ color: Color, _ text: String, _ spoken: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

struct OpenRoomForm: View {
    let titleID: String
    let name: String
    let version: String?
    let cancel: () -> Void
    let opened: (OnlineRoom) -> Void
    @ObservedObject var p2p: P2PFriends = .shared
    @State private var isPublic = false
    @State private var places = RoomPlaces.usual
    @State private var note = ""
    @State private var busy = false
    @State private var failed = false

    static let noteLimit = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(ShellStrings.text("Open a room"), selection: $isPublic) {
                Text(ShellStrings.text("Private")).tag(false)
                Text(ShellStrings.text("Public")).tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            .accessibilityIdentifier("room.kind")
            if isPublic {
                if let version {
                    LobbyPlaces(places: $places)
                    Text(ShellStrings.text("Anyone playing this game and version \(version) can find and join this room."))
                        .font(.footnote).foregroundStyle(.secondary)
                    TextField(ShellStrings.text("A note for players (optional)"), text: $note, axis: .vertical)
                        .lineLimit(1...3)
                        .onChange(of: note) { _, value in if value.count > Self.noteLimit { note = String(value.prefix(Self.noteLimit)) } }
                        .accessibilityIdentifier("lobby.note")
                } else {
                    Text(ShellStrings.text("Public rooms are off for this game because its version is unknown. Rooms with a link still work."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if failed, let notice = p2p.notice {
                Text(notice.text).font(.footnote).foregroundStyle(ShellPalette.attention)
            }
            HStack {
                Button(ShellStrings.text("Cancel"), action: cancel)
                    .buttonStyle(.bordered)
                    .shellTarget("onl.room.form.cancel", radius: ShellFocusTarget.capsule, action: cancel)
                Spacer()
                Button(action: open) {
                    if busy { ProgressView() } else { Label(ShellStrings.text("Open and play"), systemImage: isPublic ? "globe" : "person.2.fill") }
                }
                .onlinePrimaryButton()
                .disabled(!canOpen)
                .accessibilityIdentifier("room.host")
                .shellTarget("onl.room.form.open", enabled: canOpen, radius: ShellFocusTarget.capsule, action: open)
            }
        }
    }

    private var canOpen: Bool { !busy && !p2p.roomBusy && (!isPublic || version != nil) }

    private func open() {
        guard canOpen else { return }
        busy = true
        failed = false
        let opening = RoomOpening(titleID: titleID, game: name, version: version, isPublic: isPublic, places: places, note: note)
        Task {
            if !(await p2p.openRoom(opening, play: opened)) { failed = true }
            busy = false
        }
    }
}

struct LobbyPlaces: View {
    @Binding var places: Int
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Text(ShellStrings.text("Places"))
                Spacer(minLength: 8)
                TextField(ShellStrings.text("Places"), text: $text)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 56)
                    .focused($typing)
                    .onSubmit(settle)
                    .accessibilityIdentifier("lobby.places.field")
                Stepper(ShellStrings.text("Places"), value: $places, in: RoomPlaces.range).labelsHidden()
                    .accessibilityIdentifier("lobby.places")
            }
            Text(ShellStrings.text("Your own place counts. From 2 up to 32.")).font(.footnote).foregroundStyle(.secondary)
        }
        .onAppear(perform: settle)
        .onChange(of: text) { _, value in places = RoomPlaces.typed(value, current: places) }
        .onChange(of: places) { _, value in if RoomPlaces.typed(text, current: value) != value { text = String(value) } }
        .onChange(of: typing) { _, typing in if !typing { settle() } }
    }

    private func settle() { text = String(places) }
}
