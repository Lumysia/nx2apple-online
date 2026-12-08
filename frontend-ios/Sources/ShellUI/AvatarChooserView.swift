import OnlineKit
import ImageIO
import PhotosUI
import SwiftUI

struct AvatarChooserView: View {
    @ObservedObject var p2p: P2PFriends
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(AvatarAnimals.names, id: \.self) { animal in
                        let chosen = p2p.avatar == .animal(animal)
                        Button { Task { await p2p.setAvatar(animal: animal) }; dismiss() } label: {
                            ZStack {
                                Circle().fill(Color(profileHex: p2p.me?.color) ?? ShellPalette.muted.opacity(0.35))
                                Text(AvatarAnimals.emoji(animal) ?? "").font(.system(size: 38))
                            }
                            .frame(width: 64, height: 64)
                            .padding(3)
                            .overlay(Circle().strokeBorder(chosen ? ShellPalette.cream : .clear, lineWidth: 3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(animal)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                        .shellTarget("onl.friends.avatar.\(animal)", radius: ShellFocusTarget.capsule) {
                            Task { await p2p.setAvatar(animal: animal) }
                            dismiss()
                        }
                    }
                }
                .padding()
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
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let square = AvatarSquare.jpeg(data),
                       await p2p.setPicture(square) {
                        dismiss()
                    }
                }
            }
        }
        .onlineSheet("onl.friends.avatar.done")
        .presentationDetents([.medium, .large])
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
