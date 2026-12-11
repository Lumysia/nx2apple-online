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

struct RoomsEntry: View {
    @ObservedObject var p2p: P2PFriends
    let titleID: String
    let version: String?
    let browse: (RoomsSource) -> Void
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Space.s) { buttons }
                VStack(spacing: DS.Space.s) { buttons }
            }
            if version == nil {
                Text(loc.t("online.lobby.noVersion")).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var buttons: some View {
        button(loc.t("online.friendsRooms.title"), "person.2", count: p2p.rooms(.friends, titleID: titleID).count, source: .friends,
               target: "rooms.browse.friends")
        if version != nil {
            button(loc.t("online.lobby.title"), "globe", count: 0, source: .publicRooms, target: "rooms.browse")
        }
    }

    private func button(_ title: String, _ symbol: String, count: Int, source: RoomsSource, target: String) -> some View {
        Button { browse(source) } label: {
            HStack(spacing: DS.Space.xs) {
                Image(systemName: symbol)
                Text(title).lineLimit(1).fixedSize()
                if count > 0 {
                    Text(verbatim: String(count))
                        .font(DS.Font.footnote.weight(.semibold)).monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(DS.Color.accent.opacity(0.25), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityLabel(count > 0 ? title + ", " + String(count) : title)
        .padTarget(target, scope: "main") { browse(source) }
    }
}

struct RoomsSheet: View {
    @ObservedObject var p2p: P2PFriends
    let source: RoomsSource
    let titleID: String
    let version: String?
    let joined: () -> Void
    let close: () -> Void
    @EnvironmentObject private var loc: Localizer

    private var rows: [RoomsRow] { p2p.rooms(source, titleID: titleID) }

    var body: some View {
        DSScrollingSheet(width: 520, height: 480, title: title, message: message) {
            stateLine
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, room in
                        if index > 0 { CardDivider() }
                        row(room)
                    }
                }
                .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            }
            if rows.contains(where: { if case .different = OnlineLibrary.versionMatch(titleID: titleID, theirs: $0.version) { true } else { false } }) {
                Text(loc.t("online.rooms.version.joinNote")).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let notice = p2p.notice, notice == .noRoom || notice == .unreachable {
                DSRowMessageView(.warning(loc.online(notice)))
            }
        } leading: {
            if source == .publicRooms {
                Button(action: refresh) { Label(loc.t("online.lobby.refresh"), systemImage: "arrow.clockwise") }
                    .disabled(p2p.roomBusy)
                    .padTarget("publicrooms.refresh", scope: "publicrooms", enabled: !p2p.roomBusy, activate: refresh)
            }
        } buttons: {
            DSSheetPrimaryButton(loc.t("online.lobby.done"), action: close)
                .padTarget("publicrooms.done", scope: "publicrooms", focusColor: DS.Color.accentOn, activate: close)
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
        .task(id: version) {
            guard source == .publicRooms, let version else { return }
            await p2p.watchLobby(titleID: titleID, version: version)
        }
        .onDisappear { if source == .publicRooms { p2p.stopWatchingLobby() } }
    }

    private var title: String {
        loc.t(source == .publicRooms ? "online.lobby.title" : "online.friendsRooms.title")
    }

    private var message: String {
        switch source {
        case .publicRooms: String(format: loc.t("online.lobby.note"), version ?? "")
        case .friends: loc.t("online.friendsRooms.note")
        }
    }

    @ViewBuilder private var stateLine: some View {
        HStack(spacing: DS.Space.s) {
            switch source {
            case .friends:
                if rows.isEmpty {
                    Image(systemName: "person.2").foregroundStyle(DS.Color.textTertiary)
                    Text(loc.t("online.friendsRooms.none")).fixedSize(horizontal: false, vertical: true)
                }
            case .publicRooms:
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
        }
        .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
    }

    private func host(_ room: RoomsRow) -> String {
        if room.ownDevice { return String(format: loc.t("online.rooms.deviceHosting"), room.host) }
        return room.host.isEmpty ? loc.t("friends.chat.someone") : room.host
    }

    private func row(_ room: RoomsRow) -> some View {
        HStack(spacing: DS.Space.s) {
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(host(room)).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                if !room.game.isEmpty {
                    Text(room.game).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                }
                if !room.note.isEmpty {
                    Text(room.note).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                RoomVersionLabel(match: OnlineLibrary.versionMatch(titleID: titleID, theirs: room.version))
            }
            Spacer(minLength: DS.Space.s)
            if let players = room.players, let places = room.places {
                Text(String(format: loc.t("online.lobby.players"), String(players), String(places)))
                    .font(DS.Font.callout).monospacedDigit().foregroundStyle(room.full ? DS.Color.textTertiary : DS.Color.textSecondary)
            }
            if let compat = room.compat, !room.joinable {
                Text(loc.update(compat, with: room.host)).font(DS.Font.footnote).foregroundStyle(DS.Color.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Button(loc.t(room.full ? "online.lobby.full" : "online.rooms.friendJoin")) { join(room) }
                    .disabled(!room.joinable || p2p.roomBusy)
                    .accessibilityLabel(String(format: loc.t("online.lobby.joinFor"), host(room)))
                    .padTarget("publicrooms.join." + room.id, scope: "publicrooms", enabled: room.joinable && !p2p.roomBusy) { join(room) }
            }
        }
        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
    }

    private func refresh() { Task { await p2p.refreshLobby() } }

    private func join(_ room: RoomsRow) {
        Task {
            await p2p.join(room, titleID: titleID) { _ in joined() }
        }
    }
}
