import ImageIO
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
                        .accessibilityLabel(animal)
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
                        Button { ProfileSwitch.shared.setColor(id, hex) } label: {
                            Circle().fill(Color(profileHex: hex) ?? .gray).frame(width: 34, height: 34)
                                .padding(3)
                                .overlay(Circle().strokeBorder(chosen ? ShellPalette.cream : .clear, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hex)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .shellTarget("onl.friends.avatar.color.\(hex)", radius: ShellFocusTarget.capsule) { ProfileSwitch.shared.setColor(id, hex) }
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
                    ProfileSwitch.shared.setPicture(id, animal: profiles.animal(id), photo: square)
                    dismiss()
                }
            }
        }
        .onlineSheet("onl.friends.avatar.done")
        .presentationDetents([.medium, .large])
    }

    private func choose(_ animal: String) {
        ProfileSwitch.shared.setPicture(profiles.current, animal: animal, photo: nil)
        dismiss()
    }
}

enum AvatarSquare {
    static func jpeg(_ data: Data, side: Int = 128) -> Data? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: side * 4] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        let edge = min(image.width, image.height)
        let crop = CGRect(x: (image.width - edge) / 2, y: (image.height - edge) / 2, width: edge, height: edge)
        guard let square = image.cropping(to: crop),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(square, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let scaled = context.makeImage() else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, scaled, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? out as Data : nil
    }
}
