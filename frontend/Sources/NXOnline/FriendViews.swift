import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct FriendAvatar: View {
    let url: URL?
    let name: String
    let color: String?
    var emoji: String?
    var status: OnlinePresence.Status?
    var size: CGFloat = 32

    init(_ player: OnlinePlayer, friends: OnlineFriends, status: OnlinePresence.Status? = nil, size: CGFloat = 32) {
        self.init(url: friends.avatarURL(player), name: player.displayName, color: player.color, emoji: player.avatarEmoji, status: status, size: size)
    }

    init(url: URL?, name: String, color: String?, emoji: String? = nil, status: OnlinePresence.Status? = nil, size: CGFloat = 32) {
        self.url = url
        self.name = name
        self.color = color
        self.emoji = emoji
        self.status = status
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: color) ?? DS.Color.textTertiary.opacity(0.35))
            if let emoji {
                Text(emoji).font(.system(size: size * 0.6)).accessibilityHidden(true)
            } else {
                Text(name.prefix(1).uppercased()).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(DS.Color.textPrimary)
            }
            if let url {
                AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(DS.Color.separator))
        .statusDot(status.flatMap { $0 == .offline ? nil : $0.tone }, diameter: size * 0.3, avatar: size)
        .accessibilityHidden(true)
    }
}

extension NextendoPresenceFeed.Visibility {
    var status: OnlinePresence.Status { self == .offline ? .offline : self == .online ? .online : .playing }
}

extension OnlinePresence.Status {
    var tone: Color { self == .playing ? DS.Color.statusSuccess : DS.Color.statusInfo }
}

extension Color {
    init?(profileHex hex: String?) {
        guard let hex, hex.hasPrefix("#"), hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(red: Double(value >> 16 & 0xff) / 255, green: Double(value >> 8 & 0xff) / 255, blue: Double(value & 0xff) / 255)
    }
}

extension Localizer {
    func presence(_ presence: OnlinePresence) -> String {
        switch presence.status {
        case .offline: return t("nextendo.friends.offline")
        case .online: return t("nextendo.friends.online")
        case .playing:
            let game = presence.game.isEmpty ? presence.titleID : presence.game
            let line = game.isEmpty ? t("nextendo.friends.playingGame") : String(format: t("nextendo.friends.playing"), game)
            return presence.detail.isEmpty ? line : "\(line) · \(presence.detail)"
        }
    }

    func played(_ game: PlayedGame) -> String {
        let locale = Locale(identifier: lang.locales.first ?? lang.code)
        var calendar = Calendar.current
        calendar.locale = locale
        let duration = DateComponentsFormatter()
        duration.calendar = calendar
        duration.unitsStyle = .abbreviated
        duration.allowedUnits = game.seconds >= 3600 ? [.hour] : [.minute]
        var parts = [String(format: t("nextendo.friends.played"), duration.string(from: TimeInterval(max(game.seconds, 60))) ?? "")]
        if let last = game.lastPlayed { parts.append(last.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))) }
        return parts.joined(separator: " · ")
    }
}

struct PlayerRow<Trailing: View>: View {
    let name: String
    let detail: String
    var code = false
    var open: Bool?
    var rename: (() -> Void)?
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: DS.Space.s) {
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                HStack(spacing: DS.Space.xs) {
                    if let rename {
                        Button(action: rename) {
                            HStack(spacing: DS.Space.xxs) {
                                Text(name).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                                Image(systemName: "pencil").font(.system(size: 11, weight: .semibold)).foregroundStyle(DS.Color.textSecondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(name).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                    }
                    if let open {
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(DS.Color.textSecondary)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                }
                if !detail.isEmpty {
                    Text(detail).font(DS.Font.callout).monospacedDigit().foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                        .fixedSize(horizontal: code, vertical: false).help(detail)
                }
            }
            Spacer(minLength: DS.Space.s)
            HStack(spacing: DS.Space.xs) { trailing() }.launcherRowControls()
        }
        .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        .frame(minHeight: 52)
    }
}

/// The status dot on every avatar: drawn above the picture (a glass or clipped picture must not hide it), with a ring in
/// the colour behind it so it reads on any avatar colour, centred on the circle's edge at half past four.
struct StatusDot: ViewModifier {
    let color: Color?
    let diameter: CGFloat
    let avatar: CGFloat
    var ring: Color = DS.Color.background

    func body(content: Content) -> some View {
        ZStack(alignment: .bottomTrailing) {
            content
            if let color {
                Circle().fill(color).frame(width: diameter, height: diameter)
                    .background(Circle().fill(ring).padding(-2))
                    .offset(x: Self.inset(diameter, avatar), y: Self.inset(diameter, avatar))
                    .zIndex(1)
                    .accessibilityHidden(true)
            }
        }
    }

    /// From the box's corner to the point of the circle at 45°: (1 - 1/√2) of the radius in, the dot centred there.
    static func inset(_ diameter: CGFloat, _ avatar: CGFloat) -> CGFloat { diameter / 2 - avatar / 2 * (1 - 1 / 2.squareRoot()) }
}

extension View {
    func statusDot(_ color: Color?, diameter: CGFloat, avatar: CGFloat, ring: Color = DS.Color.background) -> some View {
        modifier(StatusDot(color: color, diameter: diameter, avatar: avatar, ring: ring))
    }
}
