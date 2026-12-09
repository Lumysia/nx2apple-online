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

/// The Play popover's way into the public rooms: a button that opens `PublicRoomsSheet`.
struct PublicRoomsEntry: View {
    let version: String?
    let browse: () -> Void
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(loc.t("online.lobby.title")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary)
            if version != nil {
                Button(action: browse) { Label(loc.t("online.lobby.browse"), systemImage: "globe") }
                    .padTarget("rooms.browse", scope: "main", activate: browse)
            } else {
                Text(loc.t("online.lobby.noVersion")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The public rooms of a game and the games that play with it, watched while the sheet is open.
struct PublicRoomsSheet: View {
    @ObservedObject var p2p: P2PFriends
    let titleID: String
    let version: String
    let joined: () -> Void
    let close: () -> Void
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        DSScrollingSheet(width: 520, height: 480, title: loc.t("online.lobby.title"),
                         message: String(format: loc.t("online.lobby.note"), version)) {
            stateLine
            if !p2p.lobby.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(p2p.lobby.enumerated()), id: \.element.id) { index, listing in
                        if index > 0 { CardDivider() }
                        row(listing)
                    }
                }
                .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            }
            if let notice = p2p.notice, notice == .noRoom || notice == .unreachable {
                DSRowMessageView(.warning(loc.online(notice)))
            }
        } leading: {
            Button(action: refresh) { Label(loc.t("online.lobby.refresh"), systemImage: "arrow.clockwise") }
                .disabled(p2p.roomBusy)
                .padTarget("publicrooms.refresh", scope: "publicrooms", enabled: !p2p.roomBusy, activate: refresh)
        } buttons: {
            DSSheetPrimaryButton(loc.t("online.lobby.done"), action: close)
                .padTarget("publicrooms.done", scope: "publicrooms", focusColor: DS.Color.accentOn, activate: close)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
        .task(id: version) {
            await p2p.watchLobby(titleID: titleID, version: version)
        }
        .onDisappear { p2p.stopWatchingLobby() }
    }

    @ViewBuilder private var stateLine: some View {
        HStack(spacing: DS.Space.s) {
            switch p2p.lobbySearch {
            case .off, .searching:
                ProgressView().controlSize(.small)
                Text(loc.t("online.lobby.looking"))
            case .found(let count):
                Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(DS.Color.accent)
                Text(String(format: loc.t("online.lobby.found"), String(count)))
            case .nothingYet:
                Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(DS.Color.textTertiary)
                Text(loc.t("online.lobby.nothingYet")).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
    }

    private func row(_ listing: LobbyListing) -> some View {
        HStack(spacing: DS.Space.s) {
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(listing.host.isEmpty ? loc.t("friends.chat.someone") : listing.host)
                    .font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                if !listing.game.isEmpty {
                    Text(listing.game).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                }
                if !listing.note.isEmpty {
                    Text(listing.note).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                RoomVersionLabel(match: OnlineLibrary.versionMatch(titleID: titleID, theirs: listing.version))
            }
            Spacer(minLength: DS.Space.s)
            Text(String(format: loc.t("online.lobby.players"), String(listing.players), String(listing.places)))
                .font(DS.Font.callout).monospacedDigit().foregroundStyle(listing.full ? DS.Color.textTertiary : DS.Color.textSecondary)
            Button(loc.t(listing.full ? "online.lobby.full" : "online.rooms.friendJoin")) { join(listing) }
                .disabled(listing.full || p2p.roomBusy)
                .accessibilityLabel(String(format: loc.t("online.lobby.joinFor"), listing.host))
                .padTarget("publicrooms.join." + listing.id, scope: "publicrooms", enabled: !listing.full && !p2p.roomBusy) { join(listing) }
        }
        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
    }

    private func refresh() { Task { await p2p.refreshLobby() } }

    private func join(_ listing: LobbyListing) {
        Task {
            await p2p.joinPublic(listing, titleID: titleID) { _ in joined() }
        }
    }
}
