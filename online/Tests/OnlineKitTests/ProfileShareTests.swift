import CoreGraphics
import ImageIO
import XCTest
import BurrowModel
@testable import OnlineKit

@MainActor final class ProfileShareTests: XCTestCase {
    private func profiles() -> OnlineProfiles {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("share-\(UUID().uuidString)")
        let profiles = OnlineProfiles(defaults: TestDefaults.make("share"), root: root, p2p: .sampleSetup())
        profiles.add("kai", mode: .online)
        return profiles
    }

    private func picture(width: Int, height: Int) throws -> Data {
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try XCTUnwrap(context.makeImage())
        let out = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(out, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return out as Data
    }

    func testAPictureBecomesASmallSquareOnEveryPlatform() throws {
        let square = try XCTUnwrap(AvatarSquare.jpeg(try picture(width: 900, height: 400)))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(square as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 128)
        XCTAssertEqual(image.height, 128)
        XCTAssertNil(AvatarSquare.jpeg(Data("not a picture".utf8)))
    }

    func testAPictureChosenForAProfileThatDoesNotPlayWaitsForIt() throws {
        let profiles = profiles()
        let photo = try XCTUnwrap(AvatarSquare.jpeg(try picture(width: 300, height: 300)))
        profiles.choosePicture("kai", animal: "Owl", photo: photo)
        XCTAssertEqual(profiles.animal("kai"), "Owl")
        XCTAssertNotNil(profiles.picture("kai"))
        XCTAssertEqual(profiles.profiles["kai"]?.pendingPicture, true)
    }

    func testAColourChosenForAProfileThatDoesNotPlayWaitsForIt() {
        let profiles = profiles()
        profiles.chooseColor("kai", AvatarAnimals.backgrounds[0])
        XCTAssertEqual(profiles.chosenColor("kai"), AvatarAnimals.backgrounds[0])
        XCTAssertEqual(profiles.profiles["kai"]?.pendingPicture, true)
    }

    func testSharingWithoutAnOpenPlayerKeepsThePictureAndSaysWhy() async {
        OnlineLog.clear()
        let profiles = profiles()
        await profiles.shareCurrentPicture()
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("profiles: picture of default kept here") })
    }
}
