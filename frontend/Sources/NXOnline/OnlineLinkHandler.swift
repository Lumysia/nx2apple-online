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
    }

    /// Whether two title IDs play together (one game's editions, OnlineTitles), for the launcher, which sees OnlineKit only through NXOnline.
    package static func playTogether(_ a: String, _ b: String) -> Bool { OnlineTitles.playTogether(a, b) }

    @MainActor package static func refresh(_ start: @escaping (String) -> Void) {
        OnlineLinks.refresh = start
    }

    /// A line in the links log (OnlineLinks.note): why a refresh link did or did not start a build.
    @MainActor package static func note(_ line: String) { OnlineLinks.note(line) }
}
