import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
import NextendoKit

@MainActor final class ChatCaptureTests: XCTestCase {
    func testTheChatDrawsInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        let friends = OnlineFriends.sample()
        let person = try XCTUnwrap(friends.list.friends.compactMap(\.key.p2p).first)
        XCTAssertNotNil(friends.player(person: person))
        for lang in Lang.all {
            let png = try XCTUnwrap(FriendsCaptureTests.png(ChatSheet(friends: friends, person: person) {}, loc: Localizer(lang),
                                                            size: CGSize(width: 560, height: 640)), lang.code)
            XCTAssertGreaterThan(png.count, 5_000, "the chat draws in \(lang.code)")
            if let folder { try png.write(to: folder.appendingPathComponent("chat-\(lang.code).png")) }
        }
    }

    func testOnlyPicturesTheChatCanSendAreTaken() {
        XCTAssertTrue(ChatSheet.isPicture(URL(fileURLWithPath: "/tmp/shot.png")))
        XCTAssertTrue(ChatSheet.isPicture(URL(fileURLWithPath: "/tmp/shot.JPG")))
        XCTAssertTrue(ChatSheet.isPicture(URL(fileURLWithPath: "/tmp/shot.heic")))
        XCTAssertFalse(ChatSheet.isPicture(URL(fileURLWithPath: "/tmp/notes.txt")))
        XCTAssertFalse(ChatSheet.isPicture(URL(fileURLWithPath: "/tmp/clip.mov")))
    }
}
