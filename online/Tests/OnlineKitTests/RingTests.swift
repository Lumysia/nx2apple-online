#if canImport(CoreGraphics) && canImport(ImageIO) && canImport(CoreText)
import CoreGraphics
import ImageIO
import XCTest
@testable import OnlineKit

final class RingTests: XCTestCase {
    func testANewDeviceGetsARingNoOtherWears() {
        XCTAssertEqual(AvatarAnimals.ring(avoiding: []), AvatarAnimals.rings[0])
        XCTAssertEqual(AvatarAnimals.ring(avoiding: [AvatarAnimals.rings[0], nil]), AvatarAnimals.rings[1])
        let all = AvatarAnimals.rings + [AvatarAnimals.rings[0]]
        XCTAssertEqual(AvatarAnimals.ring(avoiding: all), AvatarAnimals.rings[1])   // every one worn: the least worn
    }

    // The game's picture: the profile picture, and the device's ring around it (corners included), whatever the picture is.
    func testTheGamesPictureWearsTheDevicesRing() throws {
        let data = try XCTUnwrap(RoomProfile.jpeg(picture: nil, animal: "Otter", color: "#336699", ring: "#FF6B6B"))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil)), 0, nil))
        let corner = try pixel(image, 2, 2), edge = try pixel(image, 128, 6), inside = try pixel(image, 40, 128)
        XCTAssertTrue(close(corner, (0xFF, 0x6B, 0x6B)) && close(edge, (0xFF, 0x6B, 0x6B)), "\(corner) \(edge)")
        XCTAssertTrue(close(inside, (0x33, 0x66, 0x99)), "\(inside)")
        if let dir = ProcessInfo.processInfo.environment["RING_PREVIEW_DIR"] {   // a 64 px preview to look at
            try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("ring-256.jpg"))
        }
    }

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> (Int, Int, Int) {
        let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        let p = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return (Int(p[0]), Int(p[1]), Int(p[2]))
    }

    private func close(_ a: (Int, Int, Int), _ b: (Int, Int, Int)) -> Bool { abs(a.0 - b.0) < 24 && abs(a.1 - b.1) < 24 && abs(a.2 - b.2) < 24 }

    func testDevicesWithoutARingAllGetDifferentOnes() {
        let devices: [(device: String, added: UInt64, color: String?)] = [("ipad", 30, nil), ("mac", 10, AvatarAnimals.rings[0]), ("iphone", 20, nil)]
        let plan = AvatarAnimals.rings(filling: devices)
        XCTAssertEqual(plan, ["iphone": AvatarAnimals.rings[1], "ipad": AvatarAnimals.rings[2]])
        XCTAssertEqual(AvatarAnimals.rings(filling: devices.reversed()), plan, "every device works out the same plan")
        XCTAssertEqual(AvatarAnimals.rings(filling: [("mac", 10, "#123456")]), [:])
    }
}
#endif
