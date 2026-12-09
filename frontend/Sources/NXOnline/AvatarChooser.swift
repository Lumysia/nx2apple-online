import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

struct AvatarChooser: View {
    let done: () -> Void
    @ObservedObject private var profiles = OnlineProfiles.shared
    @EnvironmentObject private var loc: Localizer

    private let columns = Array(repeating: GridItem(.fixed(44), spacing: DS.Space.s), count: 6)
    private let swatchColumns = Array(repeating: GridItem(.fixed(30), spacing: DS.Space.s), count: 7)

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text(loc.t("friends.avatar.change")).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
            LazyVGrid(columns: columns, spacing: DS.Space.s) {
                ForEach(AvatarAnimals.names, id: \.self) { animal in
                    let chosen = profiles.picture(profiles.current) == nil && profiles.animal(profiles.current) == animal
                    Button { choose(animal) } label: {
                        FriendAvatar(url: nil, name: AvatarAnimals.displayName(animal), color: color, emoji: AvatarAnimals.look.emoji(animal), size: 40)
                            .padding(2)
                            .overlay(Circle().strokeBorder(chosen ? LauncherPalette.cream : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain).launcherHover()
                    .accessibilityLabel(AvatarAnimals.displayName(animal)).accessibilityAddTraits(chosen ? .isSelected : [])
                    .padTarget("friends.avatar.\(animal)", scope: "main") { choose(animal) }
                }
            }
            Text(loc.t("friends.avatar.background")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
            LazyVGrid(columns: swatchColumns, spacing: DS.Space.s) {
                ForEach(AvatarAnimals.backgrounds, id: \.self) { hex in
                    let chosen = profiles.chosenColor(profiles.current) == hex
                    Button { profiles.chooseColor(profiles.current, hex) } label: {
                        Circle().fill(Color(profileHex: hex) ?? .gray).frame(width: 26, height: 26)
                            .padding(2)
                            .overlay(Circle().strokeBorder(chosen ? LauncherPalette.cream : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain).launcherHover()
                    .accessibilityLabel(hex).accessibilityAddTraits(chosen ? .isSelected : [])
                    .padTarget("friends.avatar.color.\(hex)", scope: "main") { profiles.chooseColor(profiles.current, hex) }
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
        profiles.choosePicture(profiles.current, animal: animal, photo: nil)
        done()
    }

    private func choosePhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let picked = try? Data(contentsOf: url),
              let data = AvatarSquare.jpeg(picked) else { return }
        profiles.choosePicture(profiles.current, animal: profiles.animal(profiles.current), photo: data)
        done()
    }
}
