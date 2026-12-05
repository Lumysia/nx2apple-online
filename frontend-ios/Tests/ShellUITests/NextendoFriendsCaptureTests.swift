#if os(iOS)
import NextendoKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

/// The friends screen on fixture players at an iPhone's and an iPad's size, drawn on the Simulator in its language.
/// `TEST_RUNNER_NX_ONLINE_CAPTURE_DIR=<dir> xcodebuild test -scheme ShellUI-Package …` writes the PNGs (fork-checks.yml does).
@MainActor final class NextendoFriendsCaptureTests: XCTestCase {
    func testTheFriendsScreenDrawsOnAPhoneAndATablet() throws {
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        for (device, size) in [("iphone", CGSize(width: 402, height: 874)), ("ipad", CGSize(width: 1032, height: 1376))] {
            let friends = NextendoFriends.sample()
            let host = UIHostingController(rootView: NextendoFriendsView(friends: friends, presence: NextendoPresenceFeed(session: friends.session)))
            let window = UIWindow(frame: CGRect(origin: .zero, size: size))
            window.rootViewController = host
            window.isHidden = false
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            let png = UIGraphicsImageRenderer(bounds: window.bounds).pngData { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            window.isHidden = true
            XCTAssertGreaterThan(png.count, 10_000, "the friends screen draws on the \(device)")
            if let folder {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try png.write(to: folder.appendingPathComponent("friends-\(device)-\(language).png"))
            }
        }
    }
}
#endif
