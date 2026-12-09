import BurrowKit
import BurrowModel
import ImageIO
import OnlineKit
import SwiftUI

struct OnlineRoomInvite: View {
    let invite: RoomInvite
    let sender: String
    let message: String
    @ObservedObject var p2p: P2PFriends

    private static let corner = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var state: RoomInvite.State { p2p.state(of: invite) }

    private var dimmed: Bool {
        switch state {
        case .ended, .update: true
        case .open, .joined: false
        }
    }

    private var game: String {
        let name = OnlineLibrary.name(of: invite.game)
        return name.isEmpty ? ShellStrings.text("A game") : name
    }

    private var host: String {
        p2p.person(invite.host)?.displayName ?? (invite.hostName.isEmpty ? sender : invite.hostName)
    }

    private var detail: String {
        switch state {
        case .open(let players) where players > 0: ShellStrings.text("Hosted by \(host), \(String(players)) in the room")
        case .open: ShellStrings.text("Hosted by \(host)")
        case .joined: ShellStrings.text("You are in this room")
        case .ended: ShellStrings.text("Room closed")
        case .update(let compat): compat.text(with: host)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            OnlineGameIcon(titleID: invite.titleID, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(game).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if case .open = state {
                Button(ShellStrings.text("Join"), action: join)
                    .onlinePrimaryButton()
                    .disabled(p2p.roomBusy)
                    .accessibilityIdentifier("chat.join")
                    .shellTarget("onl.chat.join.\(message)", enabled: !p2p.roomBusy, radius: ShellFocusTarget.capsule, action: join)
            }
        }
        .padding(10)
        .frame(width: 300, alignment: .leading)
        .background(Color.white.opacity(0.1), in: Self.corner)
        .opacity(dimmed ? 0.55 : 1)
        .accessibilityIdentifier("chat.invite")
    }

    private func join() { Task { await OnlineLinks.join(invite.link, friends: p2p) } }
}

struct OnlineGameIcon: View {
    let titleID: String
    let size: CGFloat

    private var image: CGImage? {
        guard let url = OnlineLibrary.owned(for: titleID)?.icon, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "gamecontroller.fill").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .background(Color.white.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}
