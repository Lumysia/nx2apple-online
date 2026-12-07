import NextendoKit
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
    @State private var opening = false
    @State private var places = 4
    @State private var note = ""
    @State private var busy = false
    @State private var failed = false

    static let noteLimit = 120

    var body: some View {
        Section {
            if let version {
                if opening {
                    form(version)
                } else {
                    listings
                }
                if failed, let notice = p2p.notice {
                    Text(notice.text(server: NextendoSession.shared.server.name)).font(.footnote).foregroundStyle(ShellPalette.attention)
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
        Button { opening = true } label: { Label(ShellStrings.text("Open a public room"), systemImage: "globe") }
            .disabled(busy)
            .accessibilityIdentifier("lobby.open")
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
                .disabled(listing.full || busy)
                .accessibilityLabel(ShellStrings.text("Join \(listing.host)'s room"))
                .accessibilityIdentifier("lobby.join.\(listing.id)")
        }
    }

    @ViewBuilder private func form(_ version: String) -> some View {
        Stepper(value: $places, in: P2PFriends.lobbyPlaces) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ShellStrings.text("Places: \(String(places))")).monospacedDigit()
                Text(ShellStrings.text("Your own place counts. From 2 up to 64.")).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("lobby.places")
        TextField(ShellStrings.text("A note for players (optional)"), text: $note, axis: .vertical)
            .lineLimit(1...3)
            .onChange(of: note) { _, value in if value.count > Self.noteLimit { note = String(value.prefix(Self.noteLimit)) } }
            .accessibilityIdentifier("lobby.note")
        Text(ShellStrings.text("Anyone playing this game and version \(version) can find and join this room."))
            .font(.footnote).foregroundStyle(.secondary)
        HStack {
            Button(ShellStrings.text("Cancel")) { opening = false }
                .buttonStyle(.bordered)
            Spacer()
            Button { host(version) } label: {
                if busy { ProgressView() } else { Label(ShellStrings.text("Open and play"), systemImage: "globe") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy)
            .accessibilityIdentifier("lobby.host")
        }
    }

    private func host(_ version: String) {
        guard !busy else { return }
        busy = true
        failed = false
        Task {
            if await p2p.hostPublicRoom(titleID: titleID, version: version, game: name, places: places, note: note) {
                opening = false
                play()
            } else {
                failed = true
            }
            busy = false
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
