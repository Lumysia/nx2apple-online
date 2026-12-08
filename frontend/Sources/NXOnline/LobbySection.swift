import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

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
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(loc.t("online.lobby.title")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary)
            if let version {
                Text(String(format: loc.t("online.lobby.note"), version)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                listings
            } else {
                Text(loc.t("online.lobby.noVersion")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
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
                Text(loc.t(p2p.lobbyWatching ? "online.lobby.empty" : "online.lobby.looking"))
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
            Text(String(format: loc.t("online.lobby.players"), String(listing.players), String(listing.places)))
                .font(DS.Font.callout).monospacedDigit().foregroundStyle(listing.full ? DS.Color.textTertiary : DS.Color.textSecondary)
            Button(loc.t(listing.full ? "online.lobby.full" : "online.rooms.friendJoin")) { join(listing) }
                .disabled(listing.full || busy)
                .accessibilityLabel(String(format: loc.t("online.lobby.joinFor"), listing.host))
                .padTarget("lobby.join." + listing.id, scope: "main", enabled: !listing.full && !busy) { join(listing) }
        }
        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
    }

    private func join(_ listing: LobbyListing) {
        guard !busy, !listing.full else { return }
        busy = true
        Task {
            if await p2p.joinPublicRoom(listing, titleID: titleID) { play() }
            busy = false
        }
    }
}
