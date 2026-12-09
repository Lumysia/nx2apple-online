import BurrowModel
import OnlineKit
import PhotosUI
import SwiftUI

struct AvatarChooserView: View {
    @ObservedObject private var profiles = OnlineProfiles.shared
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
    private let swatchColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)

    var body: some View {
        let id = profiles.current
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(AvatarAnimals.names, id: \.self) { animal in
                        let chosen = profiles.picture(id) == nil && profiles.animal(id) == animal
                        Button { choose(animal) } label: {
                            ProfilePicture(image: nil, animal: animal, color: profiles.color(id), size: 64)
                                .padding(3)
                                .overlay(Circle().strokeBorder(chosen ? ShellPalette.cream : .clear, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AvatarAnimals.displayName(animal))
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .shellTarget("onl.friends.avatar.\(animal)", radius: ShellFocusTarget.capsule) { choose(animal) }
                    }
                }
                .padding()
                Text(ShellStrings.text("Background")).font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                LazyVGrid(columns: swatchColumns, spacing: 12) {
                    ForEach(AvatarAnimals.backgrounds, id: \.self) { hex in
                        let chosen = profiles.chosenColor(id) == hex
                        Button { profiles.chooseColor(id, hex) } label: {
                            Circle().fill(Color(profileHex: hex) ?? .gray).frame(width: 34, height: 34)
                                .padding(3)
                                .overlay(Circle().strokeBorder(chosen ? ShellPalette.cream : .clear, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hex)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .shellTarget("onl.friends.avatar.color.\(hex)", radius: ShellFocusTarget.capsule) { profiles.chooseColor(id, hex) }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom)
                PhotosPicker(selection: $photo, matching: .images) {
                    Label(ShellStrings.text("Choose a photo…"), systemImage: "photo").padding(.horizontal, 8)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .accessibilityIdentifier("friends.avatar.photo")
                .padding(.bottom)
            }
            .background(ShellPalette.background)
            .onlineTitle(ShellStrings.text("Change avatar"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }
                        .shellTarget("onl.friends.avatar.done", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                photo = nil
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self), let square = AvatarSquare.jpeg(data, side: 512) else { return }
                    profiles.choosePicture(id, animal: profiles.animal(id), photo: square)
                    dismiss()
                }
            }
        }
        .onlineSheet("onl.friends.avatar.done")
        .presentationDetents([.medium, .large])
    }

    private func choose(_ animal: String) {
        profiles.choosePicture(profiles.current, animal: animal, photo: nil)
        dismiss()
    }
}
