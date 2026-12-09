import OnlineKit
import SwiftUI

enum LobbyVersion {
    static func usable(_ version: String?) -> String? {
        guard let version = version?.trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty, version.utf8.count <= 16,
              !(version.hasPrefix("v") && version.dropFirst().allSatisfy(\.isNumber)) else { return nil }
        return version
    }
}

struct LobbySection: View {
    @ObservedObject var p2p: P2PFriends
    let titleID: String
    let name: String
    let version: String?
    let play: () -> Void
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        Section {
            if version != nil {
                listings
                if failed, let notice = p2p.notice {
                    Text(notice.text).font(.footnote).foregroundStyle(ShellPalette.attention)
                }
            } else {
                Text(ShellStrings.text("Public rooms are off for this game because its version is unknown. Rooms with a link still work."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text(ShellStrings.text("Public rooms"))
        } footer: {
            if let version {
                Text(ShellStrings.text("Rooms anyone playing version \(version) of this game can join."))
            }
        }
        .task(id: version) {
            guard let version else { return }
            await p2p.watchLobby(titleID: titleID, version: version)
            if Task.isCancelled { p2p.stopWatchingLobby() }
        }
        .onDisappear { p2p.stopWatchingLobby() }
    }

    @ViewBuilder private var listings: some View {
        if p2p.lobby.isEmpty {
            HStack(spacing: 10) {
                if !p2p.lobbyWatching { ProgressView() }
                Text(p2p.lobbyWatching ? ShellStrings.text("No public rooms right now.") : ShellStrings.text("Looking for rooms…"))
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(p2p.lobby) { listing in row(listing) }
        }
    }

    private func row(_ listing: LobbyListing) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(listing.host.isEmpty ? ShellStrings.text("Someone") : listing.host).lineLimit(1)
                if !listing.note.isEmpty {
                    Text(listing.note).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Text(verbatim: "\(listing.players)/\(listing.places)").font(.callout).monospacedDigit().foregroundStyle(.secondary)
            Button(listing.full ? ShellStrings.text("Full") : ShellStrings.text("Join")) { join(listing) }
                .buttonStyle(.borderedProminent)
                .disabled(listing.full || p2p.roomBusy)
                .accessibilityLabel(ShellStrings.text("Join \(listing.host)'s room"))
                .accessibilityIdentifier("lobby.join.\(listing.id)")
                .shellTarget("onl.lobby.join.\(listing.id)", enabled: !listing.full && !p2p.roomBusy, radius: ShellFocusTarget.capsule) { join(listing) }
        }
    }

    private func join(_ listing: LobbyListing) {
        guard !busy, !listing.full else { return }
        busy = true
        failed = false
        Task {
            if await p2p.joinPublicRoom(listing, titleID: titleID) { play() } else { failed = true }
            busy = false
        }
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
                .buttonStyle(.borderedProminent)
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
        Task {
            let done = if isPublic, let version {
                await p2p.hostPublicRoom(titleID: titleID, version: version, game: name, places: places, note: note)
            } else {
                await p2p.hostRoom(titleID: titleID, game: name)
            }
            if done, let room = p2p.room {
                opened(room)
            } else {
                failed = true
            }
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
