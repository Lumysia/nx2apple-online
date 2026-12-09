import OnlineKit
import SwiftUI

enum LobbyVersion {
    static func usable(_ version: String?) -> String? {
        guard let version = version?.trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty, version.utf8.count <= 16,
              !(version.hasPrefix("v") && version.dropFirst().allSatisfy(\.isNumber)) else { return nil }
        return version
    }
}

struct PublicRoomsSection: View {
    let titleID: String
    let version: String?
    let play: () -> Void
    @State private var browsing = false

    var body: some View {
        Section {
            if let version {
                Button { browsing = true } label: {
                    Label(ShellStrings.text("Browse public rooms"), systemImage: "globe").labelStyle(SettingsRowLabelStyle())
                }
                .accessibilityIdentifier("lobby.browse")
                .shellTarget("onl.lobby.browse") { browsing = true }
                .sheet(isPresented: $browsing) {
                    PublicRoomsSheet(titleID: titleID, version: version) {
                        browsing = false
                        play()
                    }
                }
            } else {
                Text(ShellStrings.text("Public rooms are off for this game because its version is unknown. Rooms with a link still work."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text(ShellStrings.text("Public rooms"))
        }
    }
}

struct PublicRoomsSheet: View {
    let titleID: String
    let version: String
    let joined: () -> Void
    @ObservedObject var p2p: P2PFriends = .shared
    @Environment(\.dismiss) private var dismiss
    @State private var joining: String?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    searchLine
                    ForEach(p2p.lobby) { listing in row(listing) }
                    if failed, let notice = p2p.notice {
                        Text(notice.text).font(.footnote).foregroundStyle(ShellPalette.attention)
                    }
                } footer: {
                    Text(ShellStrings.text("Rooms anyone playing version \(version) of this game can join."))
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Public rooms"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { refresh() } label: { Label(ShellStrings.text("Refresh"), systemImage: "arrow.clockwise") }
                        .accessibilityIdentifier("lobby.refresh")
                        .shellTarget("onl.lobby.refresh", radius: ShellFocusTarget.capsule, action: refresh)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }
                        .accessibilityIdentifier("lobby.done")
                        .shellTarget("onl.lobby.done", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
            .task(id: version) { await p2p.watchLobby(titleID: titleID, version: version) }
            .onDisappear { p2p.stopWatchingLobby() }
        }
        .onlineSheet("onl.lobby.done")
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private var searchLine: some View {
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

    private func row(_ listing: LobbyListing) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(listing.host.isEmpty ? ShellStrings.text("Someone") : listing.host).lineLimit(1)
                if !listing.game.isEmpty {
                    Text(listing.game).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                if !listing.note.isEmpty {
                    Text(listing.note).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                RoomVersionLabel(match: OnlineLibrary.versionMatch(titleID: titleID, theirs: listing.version))
            }
            Spacer(minLength: 8)
            if joining == listing.id { ProgressView() }
            Text(verbatim: "\(listing.players)/\(listing.places)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            Button(listing.full ? ShellStrings.text("Full") : ShellStrings.text("Join")) { join(listing) }
                .onlinePrimaryButton()
                .disabled(listing.full || joining != nil)
                .accessibilityLabel(ShellStrings.text("Join \(listing.host)'s room"))
                .accessibilityIdentifier("lobby.join.\(listing.id)")
                .shellTarget("onl.lobby.join.\(listing.id)", enabled: !listing.full && joining == nil, radius: ShellFocusTarget.capsule) { join(listing) }
        }
    }

    private func refresh() { Task { await p2p.refreshLobby() } }

    private func join(_ listing: LobbyListing) {
        guard joining == nil, !listing.full else { return }
        joining = listing.id
        failed = false
        Task {
            if !(await p2p.joinPublic(listing, titleID: titleID) { _ in joined() }) { failed = true }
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
