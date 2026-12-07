import ImageIO
import NextendoKit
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
                Text(AvatarAnimals.emoji(animal) ?? "🙂").font(.system(size: size * 0.56))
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
            .overlay(alignment: .bottomTrailing) {
                if connected {
                    Circle().fill(ShellPalette.ready).frame(width: 10, height: 10)
                        .overlay(Circle().stroke(ShellPalette.background, lineWidth: 2))
                        .offset(x: 2, y: 2)
                }
            }
            .frame(minWidth: 30, minHeight: 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ShellStrings.text("Playing as \(name)"))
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
        .accessibilityIdentifier("shellSettings.profiles.ask")
        .shellTarget("shs.profiles.ask") { profiles.askAtLaunch.toggle() }
    }
}

struct OfflineProfileSection: View {
    @ObservedObject private var profiles = OnlineProfiles.shared

    var body: some View {
        Section {
            HStack(spacing: 12) {
                profiles.face(profiles.current, size: 44)
                Text(ShellStrings.text("This profile plays offline.")).font(.headline)
            }
            Button(ShellStrings.text("Go online"), action: goOnline)
                .accessibilityIdentifier("friends.goOnline")
        } footer: {
            Text(ShellStrings.text("Go online to add friends, play in rooms and sync saves with your other devices."))
        }
    }

    private func goOnline() {
        let id = profiles.current
        Task { await profiles.goOnline(id) }
    }
}
