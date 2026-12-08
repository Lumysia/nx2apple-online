import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct AvatarChooser: View {
    let done: () -> Void
    @ObservedObject private var profiles = OnlineProfiles.shared
    @EnvironmentObject private var loc: Localizer

    private let columns = Array(repeating: GridItem(.fixed(44), spacing: DS.Space.s), count: 6)
    private let swatchColumns = Array(repeating: GridItem(.fixed(30), spacing: DS.Space.s), count: 7)
    private var profileSync: ProfileSync { ProfileSync.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text(loc.t("friends.avatar.change")).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
            LazyVGrid(columns: columns, spacing: DS.Space.s) {
                ForEach(AvatarAnimals.names, id: \.self) { animal in
                    let chosen = profiles.picture(profiles.current) == nil && profiles.animal(profiles.current) == animal
                    Button { choose(animal) } label: {
                        FriendAvatar(url: nil, name: animal, color: color, emoji: AvatarAnimals.emoji(animal), size: 40)
                            .padding(2)
                            .overlay(Circle().strokeBorder(chosen ? LauncherPalette.cream : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain).launcherHover()
                    .accessibilityLabel(animal).accessibilityAddTraits(chosen ? .isSelected : [])
                    .padTarget("friends.avatar.\(animal)", scope: "main") { choose(animal) }
                }
            }
            Text(loc.t("friends.avatar.background")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
            LazyVGrid(columns: swatchColumns, spacing: DS.Space.s) {
                ForEach(AvatarAnimals.backgrounds, id: \.self) { hex in
                    let chosen = profiles.chosenColor(profiles.current) == hex
                    Button { profileSync.setColor(profiles.current, hex) } label: {
                        Circle().fill(Color(profileHex: hex) ?? .gray).frame(width: 26, height: 26)
                            .padding(2)
                            .overlay(Circle().strokeBorder(chosen ? LauncherPalette.cream : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain).launcherHover()
                    .accessibilityLabel(hex).accessibilityAddTraits(chosen ? .isSelected : [])
                    .padTarget("friends.avatar.color.\(hex)", scope: "main") { profileSync.setColor(profiles.current, hex) }
                }
            }
            Button(loc.t("friends.avatar.photo"), action: choosePhoto)
                .buttonStyle(LauncherSecondaryButtonStyle())
                .padTarget("friends.avatar.photo", scope: "main", activate: choosePhoto)
        }
        .padding(DS.Space.m)
        .frame(width: 6 * 44 + 5 * DS.Space.s + 2 * DS.Space.m)
    }

    private var color: String? { profiles.color(profiles.current) }

    private func choose(_ animal: String) {
        ProfileSync.shared.setPicture(profiles.current, animal: animal, photo: nil)
        done()
    }

    private func choosePhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url),
              let data = AvatarPicture.square(image) else { return }
        ProfileSync.shared.setPicture(profiles.current, animal: profiles.animal(profiles.current), photo: data)
        done()
    }
}

enum AvatarPicture {
    static func square(_ image: NSImage, side: Int = 128) -> Data? {
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let edge = min(source.width, source.height)
        let crop = CGRect(x: (source.width - edge) / 2, y: (source.height - edge) / 2, width: edge, height: edge)
        guard let square = source.cropping(to: crop),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(square, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let scaled = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: scaled).representation(using: .jpeg, properties: [.compressionFactor: 0.8])
    }
}
