import SwiftUI
import AppKit
import NXLauncher
import NXModel
import BurrowKit
import BurrowModel
import OnlineKit

struct RoomInviteCard: View {
    let invite: RoomInvite
    let sender: String
    let message: String
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer

    private var state: RoomInvite.State { p2p.state(of: invite) }
    private var ended: Bool {
        switch state {
        case .ended, .update: true
        case .open, .joined: false
        }
    }

    private var game: String {
        let name = OnlineLibrary.name(of: invite.game)
        return name.isEmpty ? loc.t("online.invite.game") : name
    }

    private var host: String {
        p2p.person(invite.host)?.displayName ?? (invite.hostName.isEmpty ? sender : invite.hostName)
    }

    private var detail: String {
        switch state {
        case .open(let players) where players > 0: String(format: loc.t("online.invite.open"), host, String(players))
        case .open: String(format: loc.t("online.invite.hosted"), host)
        case .joined: loc.t("online.invite.joined")
        case .ended: loc.t("online.invite.ended")
        case .update(let compat): loc.update(compat, with: host)
        }
    }

    var body: some View {
        HStack(spacing: DS.Space.s) {
            GameIcon(titleID: invite.titleID, size: 40)
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(game).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Text(detail).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(2)
            }
            Spacer(minLength: DS.Space.s)
            if case .open = state {
                Button(loc.t("online.rooms.friendJoin"), action: join)
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .disabled(p2p.roomBusy)
                    .padTarget("chat.invite." + message, scope: "main", enabled: !p2p.roomBusy, activate: join)
            }
        }
        .padding(DS.Space.s)
        .frame(width: 320, alignment: .leading)
        .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.card))
        .opacity(ended ? 0.55 : 1)
        .accessibilityElement(children: .combine)
    }

    private func join() { Task { await OnlineLinks.join(invite.link, friends: p2p) } }
}

struct GameIcon: View {
    let titleID: String
    let size: CGFloat

    var body: some View {
        Group {
            if let url = OnlineLibrary.owned(for: titleID)?.icon, let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "gamecontroller.fill").font(.system(size: size * 0.45)).foregroundStyle(DS.Color.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: size * 0.22))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
}
