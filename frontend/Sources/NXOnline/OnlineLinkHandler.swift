import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import OnlineKit

package enum OnlineLinkHandler {
    @MainActor package static func open(_ urls: [URL]) {
        for url in urls { OnlineLinks.open(url) }
    }

    @MainActor package static func play(_ start: @escaping (String) -> Void) {
        OnlineLinks.play = start
        RunningGames.titles = { runningGames().map(\.titleID) }
        RunningGames.quit = { titleID in runningGames().filter { $0.titleID == titleID.uppercased() }.forEach { _ = $0.app.terminate() } }
    }

    /// The game apps running now, by the title id in their Info.plist (`DMTitleID`).
    @MainActor static func runningGames() -> [(app: NSRunningApplication, titleID: String)] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard let url = app.bundleURL,
                  let titleID = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist"))?["DMTitleID"] as? String else { return nil }
            return (app, titleID.uppercased())
        }
    }

    @MainActor package static func playTogether(_ a: String, _ b: String) -> Bool { OnlineTitles.playTogether(a, b) }

    @MainActor package static func refresh(_ start: @escaping (String) -> Void) {
        OnlineLinks.refresh = start
    }

    @MainActor package static func note(_ line: String) { OnlineLinks.note(line) }
}
