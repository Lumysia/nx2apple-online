import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
import OnlineKit

@MainActor final class OpenRoomCaptureTests: XCTestCase {
    func testTheOpenRoomFormDrawsPrivateAndPublicInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        for lang in Lang.all {
            let loc = Localizer(lang)
            for (name, isPublic) in [("private", false), ("public", true)] {
                let form = OpenRoomForm(p2p: .sample(hosting: nil), titleID: "010047700D540000", name: "Clubhouse Games", version: "1.0.0",
                                        cancel: {}, opened: { _ in }, isPublic: isPublic)
                    .padding(DS.Space.l).frame(width: 360).background(DS.Color.surface).clipShape(RoundedRectangle(cornerRadius: 12))
                let png = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage { form }, loc: loc,
                                                                size: CGSize(width: 420, height: 360)), "\(name) \(lang.code)")
                XCTAssertGreaterThan(png.count, 5_000, "the \(name) room form draws in \(lang.code)")
                if let folder { try png.write(to: folder.appendingPathComponent("open-room-\(name)-\(lang.code).png")) }
            }
        }
    }
}
