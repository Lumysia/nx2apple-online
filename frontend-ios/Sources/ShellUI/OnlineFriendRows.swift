import OnlineKit
import SwiftUI

struct FriendLine<Trailing: View>: View {
    let player: OnlinePlayer
    let detail: String
    var detailColor: Color = .secondary
    var code = false
    var emphasized = false
    var starred = false
    var detailLines = 1
    let friends: OnlineFriends
    let trailing: Trailing

    init(player: OnlinePlayer, detail: String, detailColor: Color = .secondary, code: Bool = false, emphasized: Bool = false,
         starred: Bool = false, detailLines: Int = 1, friends: OnlineFriends, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.player = player
        self.detail = detail
        self.detailColor = detailColor
        self.code = code
        self.emphasized = emphasized
        self.starred = starred
        self.detailLines = detailLines
        self.friends = friends
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            FriendPicture(player: player, friends: friends, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(player.displayName).font(.body.weight(emphasized ? .semibold : .regular)).lineLimit(1)
                    if starred { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.secondary) }
                }
                if !detail.isEmpty {
                    Text(detail).font(.footnote).monospacedDigit().foregroundStyle(detailColor).lineLimit(detailLines)
                        .fixedSize(horizontal: code, vertical: false)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
    }
}

struct FriendRow: View {
    let player: OnlinePlayer
    @ObservedObject var friends: OnlineFriends
    let unread: Int

    private var room: String? { player.presence.room.flatMap { friends.p2p.room?.link == $0 ? nil : $0 } }

    var body: some View {
        FriendLine(player: player, detail: player.statusText, detailColor: player.presence.status.textColor, emphasized: unread > 0,
                   starred: player.favorite, detailLines: 2, friends: friends) {
            if let room {
                Button(ShellStrings.text("Join")) { join(room) }
                    .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black).controlSize(.small)
                    .accessibilityIdentifier("friends.join.\(player.key.tag)")
                    .shellTarget("onl.friends.join.\(player.key.tag)", radius: ShellFocusTarget.capsule) { join(room) }
            }
            if player.muted { Image(systemName: "bell.slash.fill").font(.caption).foregroundStyle(.secondary) }
            CountBadge(count: unread)
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(unread > 0 ? ShellStrings.text("\(String(unread)) unread") : "")
    }

    private func join(_ room: String) {
        Task { await OnlineLinks.join(room, friends: friends.p2p) }
    }
}

struct GroupRow: View {
    let group: ChatGroup
    let unread: Int

    var body: some View {
        HStack(spacing: 12) {
            GroupPicture(key: group.id, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name).font(.body.weight(unread > 0 ? .semibold : .regular)).lineLimit(1)
                Text(ShellStrings.text("\(String(group.members)) members")).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            CountBadge(count: unread)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(unread > 0 ? ShellStrings.text("\(String(unread)) unread") : "")
    }
}

struct RequestButtons: View {
    let player: OnlinePlayer
    let friends: OnlineFriends
    let iconOnly: Bool

    var body: some View {
        HStack(spacing: 8) {
            Button { Task { await friends.perform(.decline, on: player) } } label: {
                Label(ShellStrings.text("Decline"), systemImage: "xmark")
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(ShellStrings.text("Decline"))
            .accessibilityIdentifier("friends.decline.\(player.key.tag)")
            .shellTarget("onl.friends.decline.\(player.key.tag)", radius: ShellFocusTarget.capsule) {
                Task { await friends.perform(.decline, on: player) }
            }
            Button { Task { await friends.perform(.accept, on: player) } } label: {
                Label(ShellStrings.text("Accept"), systemImage: "checkmark")
            }
            .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black)
            .accessibilityLabel(ShellStrings.text("Accept"))
            .accessibilityIdentifier("friends.accept.\(player.key.tag)")
            .shellTarget("onl.friends.accept.\(player.key.tag)", radius: ShellFocusTarget.capsule) {
                Task { await friends.perform(.accept, on: player) }
            }
        }
        .labelStyle(RequestLabelStyle(iconOnly: iconOnly))
        .controlSize(.small)
        .lineLimit(1)
        .fixedSize()
    }
}

struct RequestLabelStyle: LabelStyle {
    let iconOnly: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly { configuration.icon } else { configuration.title }
    }
}

struct FriendPicture: View {
    let player: OnlinePlayer?
    let friends: OnlineFriends
    let size: CGFloat
    var status: OnlinePresence.Status?

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: player?.color) ?? ShellPalette.muted.opacity(0.35))
            if let emoji = player?.avatarEmoji {
                Text(emoji).font(.system(size: size * 0.6))
            } else if let player {
                Text(player.displayName.prefix(1).uppercased()).font(.system(size: size * 0.42, weight: .semibold))
            } else {
                Image(systemName: "person.fill").font(.system(size: size * 0.46)).foregroundStyle(.white.opacity(0.7))
            }
            if let player {
                AsyncImage(url: friends.avatarURL(player)) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .statusDot((status ?? player?.presence.status)?.dotColor, diameter: size * 0.3, avatar: size)
        .accessibilityHidden(true)
    }
}

struct MyPicture: View {
    let size: CGFloat
    var status: OnlinePresence.Status?
    @ObservedObject private var profiles = OnlineProfiles.shared

    var body: some View {
        profiles.face(profiles.current, size: size).statusDot(status?.dotColor, diameter: size * 0.3, avatar: size)
    }
}

extension OnlinePresence.Status {
    var dotColor: Color? {
        switch self {
        case .offline: nil
        case .online: .blue
        case .playing: ShellPalette.ready
        }
    }

    var textColor: Color { self == .playing ? ShellPalette.ready : .secondary }
}

extension OnlinePresence {
    @MainActor var text: String {
        switch status {
        case .offline: return ShellStrings.text("Offline")
        case .online: return ShellStrings.text("Online")
        case .playing:
            let name = OnlineLibrary.name(of: self)
            let line = name.isEmpty ? ShellStrings.text("Playing a game") : ShellStrings.text("Playing \(name)")
            return detail.isEmpty ? line : "\(line) · \(detail)"
        }
    }
}

extension OnlinePlayer {
    @MainActor var statusText: String {
        guard presence.status == .offline, let lastSeen, Date().timeIntervalSince(lastSeen) > 60 else { return presence.text }
        return ShellStrings.text("Last online \(lastSeen.formatted(.relative(presentation: .named)))")
    }
}

extension Color {
    init?(profileHex hex: String?) {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double(value >> 16 & 0xff) / 255, green: Double(value >> 8 & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }
}

extension OnlinePresenceFeed.Visibility {
    var status: OnlinePresence.Status { self == .offline ? .offline : self == .online ? .online : .playing }
}

extension OnlineFriends {
    func player(person: String) -> OnlinePlayer? {
        (list.friends + list.requests + list.sent + blocked).first { $0.key.p2p == person }
    }
}

extension OnlineFriends {
    func strangers() -> [ChatConversation] {
        let known = Set((list.friends + list.requests + list.sent + blocked).compactMap(\.key.p2p))
        return p2p.chatList.filter { !known.contains($0.person) && p2p.group($0.person) == nil }
    }
}
