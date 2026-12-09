import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
@testable import OnlineKit

@MainActor final class DeviceSyncCaptureTests: XCTestCase {
    func testTheSyncSheetDrawsEachStateInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let p2p = P2PFriends.sample(hosting: nil)
        let states: [(String, DeviceSync)] = [("waiting", .waiting(messages: 12, chats: 3)), ("syncing", .syncing(received: 240, expected: 600, fraction: 0.4)),
                                              ("unreachable", .unreachable)]
        for lang in Lang.all {
            let loc = Localizer(lang)
            for (name, sync) in states {
                let png = try XCTUnwrap(FriendsCaptureTests.png(DeviceSyncSheet(p2p: p2p, sync: sync), loc: loc, size: CGSize(width: 520, height: 420)), lang.code)
                XCTAssertGreaterThan(png.count, 3_000, "the sync sheet (\(name)) draws in \(lang.code)")
                if let folder { try png.write(to: folder.appendingPathComponent("device-sync-\(name)-\(lang.code).png")) }
            }
        }
    }
}
