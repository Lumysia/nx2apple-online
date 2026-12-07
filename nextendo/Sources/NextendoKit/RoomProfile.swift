#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// What the player looks like to a game in a room, as a console user's profile: the player's name as the user's nickname
/// (DM_ROOM_NICK) and their picture, or their animal on its colour, as the user's 256x256 baseline JPEG profile image
/// (DM_ROOM_PICTURE). Games show these to the others in local play (names in the lobby, icons next to them).
public enum RoomProfile {
    public static let side = 256

    /// The nickname a game accepts: at most 32 bytes of UTF-8, cut on a character boundary. With `device` (another of the
    /// player's devices is in the same room), " (<device>)" follows the name, and the name is what gets shortened.
    public static func nickname(_ name: String, device: String? = nil) -> String {
        let device = device?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !device.isEmpty else { return fit(name, 32) }
        let suffix = " (" + fit(device, 32 - 4) + ")"
        let room = 32 - suffix.utf8.count
        let short = fit(name, room)
        return short.isEmpty ? fit(device, 32) : short + suffix
    }

    private static func fit(_ text: String, _ bytes: Int) -> String {
        var out = ""
        for character in text.trimmingCharacters(in: .whitespacesAndNewlines) {
            if (out + String(character)).utf8.count > bytes { break }
            out.append(character)
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// Writes `<folder>/room-profile.jpg` and returns the environment for the engine; nil values are left out.
    public static func environment(name: String, device: String? = nil, picture: URL?, animal: String, color: String, ring: String? = nil,
                                   in folder: URL) -> [String: String] {
        var environment: [String: String] = [:]
        let nick = nickname(name, device: device)
        if !nick.isEmpty { environment["DM_ROOM_NICK"] = nick }
        let file = folder.appendingPathComponent("room-profile.jpg")
        if let data = jpeg(picture: picture, animal: animal, color: color, ring: ring) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if (try? data.write(to: file, options: .atomic)) != nil { environment["DM_ROOM_PICTURE"] = file.path }
        }
        return environment
    }

    /// A 256x256 baseline JPEG: the picture filling the square, or the animal's emoji on its colour; with `ring`, the
    /// device's ring around it (a band of a tenth of the side, and the corners outside it), so a round crop and a square one
    /// both show which device plays.
    public static func jpeg(picture: URL?, animal: String, color: String, ring: String? = nil) -> Data? {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let square = CGRect(x: 0, y: 0, width: side, height: side)
        context.setFillColor(cgColor(hex: color))
        context.fill(square)
        if let picture, let source = CGImageSourceCreateWithURL(picture as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let scale = max(CGFloat(side) / w, CGFloat(side) / h)
            let drawn = CGSize(width: w * scale, height: h * scale)
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: (CGFloat(side) - drawn.width) / 2, y: (CGFloat(side) - drawn.height) / 2,
                                           width: drawn.width, height: drawn.height))
        } else if let emoji = AvatarAnimals.emoji(animal) {
            let font = CTFontCreateWithName("Apple Color Emoji" as CFString, 168, nil)
            let text = NSAttributedString(string: emoji, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            let line = CTLineCreateWithAttributedString(text)
            let bounds = CTLineGetImageBounds(line, context)
            context.textPosition = CGPoint(x: (CGFloat(side) - bounds.width) / 2 - bounds.minX, y: (CGFloat(side) - bounds.height) / 2 - bounds.minY)
            CTLineDraw(line, context)
        }
        if let ring {
            let band = CGFloat(side) / 10
            let outside = CGMutablePath()
            outside.addRect(square)
            outside.addEllipse(in: square.insetBy(dx: band, dy: band))
            context.addPath(outside)
            context.setFillColor(cgColor(hex: ring))
            context.fillPath(using: .evenOdd)
        }
        guard let image = context.makeImage() else { return nil }
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return out as Data
    }

    static func cgColor(hex: String) -> CGColor {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt32(digits, radix: 16) ?? 0x9fb8d6
        return CGColor(red: CGFloat((value >> 16) & 0xff) / 255, green: CGFloat((value >> 8) & 0xff) / 255,
                       blue: CGFloat(value & 0xff) / 255, alpha: 1)
    }
}
#endif
