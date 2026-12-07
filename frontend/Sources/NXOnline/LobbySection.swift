import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

package enum LobbyVersion {
    package static func usable(_ version: String?) -> String? {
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
    @EnvironmentObject private var loc: Localizer
    @State private var opening = false
    @State private var places = 4
    @State private var note = ""
    @State private var busy = false
    @State private var failed = false

    static let noteLimit = 120

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(loc.t("nextendo.lobby.title")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary)
            if let version {
                Text(String(format: loc.t("nextendo.lobby.note"), version)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if opening {
                    form(version)
                } else {
                    listings
                }
                if failed, case .friends(let reason) = p2p.notice {
                    DSRowMessageView(.warning(reason))
                }
            } else {
                Text(loc.t("nextendo.lobby.noVersion")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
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
            HStack(spacing: DS.Space.s) {
                if !p2p.lobbyWatching { ProgressView().controlSize(.small) }
                Text(loc.t(p2p.lobbyWatching ? "nextendo.lobby.empty" : "nextendo.lobby.looking"))
                    .font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(p2p.lobby.enumerated()), id: \.element.id) { index, listing in
                        if index > 0 { CardDivider() }
                        row(listing)
                    }
                }
            }
            .frame(maxHeight: 220)
            .fixedSize(horizontal: false, vertical: p2p.lobby.count <= 3)
            .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        }
        Button { opening = true } label: { Label(loc.t("nextendo.lobby.open"), systemImage: "globe") }
            .disabled(busy)
            .padTarget("lobby.open", scope: "main") { opening = true }
    }

    private func row(_ listing: LobbyListing) -> some View {
        HStack(spacing: DS.Space.s) {
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(listing.host.isEmpty ? loc.t("friends.chat.someone") : listing.host)
                    .font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                if !listing.note.isEmpty {
                    Text(listing.note).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DS.Space.s)
            Text(String(format: loc.t("nextendo.lobby.players"), String(listing.players), String(listing.places)))
                .font(DS.Font.callout).monospacedDigit().foregroundStyle(listing.full ? DS.Color.textTertiary : DS.Color.textSecondary)
            Button(loc.t(listing.full ? "nextendo.lobby.full" : "nextendo.rooms.friendJoin")) { join(listing) }
                .disabled(listing.full || busy)
                .accessibilityLabel(String(format: loc.t("nextendo.lobby.joinFor"), listing.host))
                .padTarget("lobby.join." + listing.id, scope: "main", enabled: !listing.full && !busy) { join(listing) }
        }
        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
    }

    private func form(_ version: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(spacing: DS.Space.s) {
                Text(String(format: loc.t("nextendo.lobby.places"), String(places))).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                    .monospacedDigit()
                Spacer(minLength: DS.Space.s)
                Stepper(loc.t("nextendo.lobby.placesLabel"), value: $places, in: P2PFriends.lobbyPlaces).labelsHidden()
                    .padTarget("lobby.places", scope: "main", adjust: step)
            }
            Text(loc.t("nextendo.lobby.placesNote")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            OnlineField(placeholder: loc.t("nextendo.lobby.notePlaceholder"), text: $note, label: loc.t("nextendo.lobby.noteLabel"),
                        onSubmit: { host(version) })
                .onChange(of: note) { value in if value.count > Self.noteLimit { note = String(value.prefix(Self.noteLimit)) } }
            HStack(spacing: DS.Space.s) {
                Button(loc.t("nextendo.lobby.cancel")) { opening = false }
                    .padTarget("lobby.cancel", scope: "main") { opening = false }
                Spacer(minLength: DS.Space.s)
                Button { host(version) } label: {
                    LauncherHeroActionLabel(title: loc.t("nextendo.lobby.openAndPlay"), symbol: "globe", loading: busy)
                }
                .buttonStyle(LauncherActionButtonStyle())
                .disabled(busy)
                .padTarget("lobby.host", scope: "main") { host(version) }
            }
        }
    }

    private func step(_ by: Int) {
        places = min(max(places + by, P2PFriends.lobbyPlaces.lowerBound), P2PFriends.lobbyPlaces.upperBound)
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
            if await p2p.joinPublicRoom(listing, titleID: titleID) { play() }
            busy = false
        }
    }
}
