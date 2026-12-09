import BurrowModel
import ImageIO
import OnlineKit
import SwiftUI

struct ProfilePicture: View {
    var image: CGImage?
    let animal: String
    let color: String
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: color) ?? ShellPalette.muted.opacity(0.35))
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Text(AvatarAnimals.look.emoji(animal) ?? "🙂").font(.system(size: size * 0.56))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

@MainActor
enum ProfilePictures {
    private static var cache: [URL: (date: Date, image: CGImage)] = [:]

    static func image(_ url: URL?) -> CGImage? {
        guard let url else { return nil }
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        if let hit = cache[url], hit.date == date { return hit.image }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return image(data).map { image in
            cache[url] = (date, image)
            return image
        }
    }

    static func image(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

extension OnlineProfiles {
    func face(_ id: String, size: CGFloat) -> ProfilePicture {
        ProfilePicture(image: ProfilePictures.image(picture(id)), animal: animal(id), color: color(id), size: size)
    }

    func name(of profile: ShellPlayerProfile?) -> String {
        let shown = shownName(profile?.id ?? Self.defaultID, launcher: profile?.name ?? "")
        return shown.isEmpty ? ShellStrings.text("Player 1") : shown
    }
}

struct ProfileToolbarLabel: View {
    let id: String
    let name: String
    @ObservedObject private var profiles = OnlineProfiles.shared
    @ObservedObject private var p2p = P2PFriends.shared

    private var online: Bool { profiles.isOnline(id) }
    private var connected: Bool { online && profiles.current == id && p2p.phase == .ready }

    var body: some View {
        profiles.face(id, size: 30)
            .statusDot(connected ? Person.Status.online.dotColor : nil, diameter: 10, avatar: 30)
            .frame(minWidth: 30, minHeight: 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ShellStrings.text("Playing as \(profiles.shownName(id, launcher: name))"))
            .accessibilityValue(connected ? ShellStrings.text("Online") : online ? ShellStrings.text("Connecting") : ShellStrings.text("Plays offline"))
    }
}

struct ProfileAskToggle: View {
    @ObservedObject private var profiles = OnlineProfiles.shared

    var body: some View {
        Toggle(isOn: $profiles.askAtLaunch) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ShellStrings.text("Ask who's playing when the app opens"))
                Text(ShellStrings.text("Shows your profiles each time the app starts.")).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .toggleStyle(NativeCreamToggleStyle())
        .accessibilityIdentifier("profile.ask")
        .shellTarget("onl.profile.ask") { profiles.askAtLaunch.toggle() }
    }
}

struct OfflineProfileSection: View {
    var showsFace = true
    @ObservedObject private var profiles = OnlineProfiles.shared

    var body: some View {
        Section {
            HStack(spacing: 12) {
                if showsFace { profiles.face(profiles.current, size: 44) }
                Text(ShellStrings.text("This profile plays offline.")).font(.headline)
            }
            Button(ShellStrings.text("Go online"), action: goOnline)
                .accessibilityIdentifier("friends.goOnline")
                .shellTarget("onl.friends.goOnline", action: goOnline)
        } footer: {
            Text(ShellStrings.text("Go online to add friends, play in rooms and sync saves with your other devices."))
        }
    }

    private func goOnline() {
        let id = profiles.current
        Task { await profiles.goOnline(id) }
    }
}

/// The status dot on every avatar: drawn above the picture (a glass or clipped picture must not hide it), with a ring in
/// the colour behind it so it reads on any avatar colour, centred on the circle's edge at half past four.
struct StatusDot: ViewModifier {
    let color: Color?
    let diameter: CGFloat
    let avatar: CGFloat
    var ring: Color = ShellPalette.background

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
    func statusDot(_ color: Color?, diameter: CGFloat, avatar: CGFloat, ring: Color = ShellPalette.background) -> some View {
        modifier(StatusDot(color: color, diameter: diameter, avatar: avatar, ring: ring))
    }
}
