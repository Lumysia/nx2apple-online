import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import OnlineKit

@MainActor
package enum OnlineGameStart {
    package static func start(_ titleID: String, _ go: @escaping ([String: String]) -> Void) {
        let go = { (environment: [String: String]) in go(withRoomTexts(environment)) }
        if let now = OnlineLaunch.immediate(titleID: titleID) {
            go(now)
            share(titleID)
            return
        }
        Task { @MainActor in
            switch await OnlineLaunch.environment(titleID: titleID) {
            case .ready(let environment):
                go(environment)
            case .roomLost:
                guard playOffline() else { return }
                go(OnlineLaunch.offline())
            }
            share(titleID)
        }
    }

    static func withRoomTexts(_ environment: [String: String]) -> [String: String] {
        guard let ip = environment["DM_VLAN_IP"], !ip.isEmpty else { return environment }
        var environment = environment
        environment["DM_DISCONNECT_ROOM_TEXT"] = L10n.string("rooms.padGone", Lang.interface)
        return environment
    }

    private static func playOffline() -> Bool {
        func t(_ key: String) -> String { L10n.string(key, Lang.interface) }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = t("rooms.lost.title")
        alert.informativeText = t("rooms.lost.message")
        alert.addButton(withTitle: t("rooms.lost.offline"))
        alert.addButton(withTitle: t("rooms.lost.cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    private static func share(_ titleID: String) {
        OnlinePresenceFeed.shared.playing(titleID) { running(titleID) }
    }

    static func running(_ titleID: String) -> Bool {
        NSWorkspace.shared.runningApplications.contains { app in
            guard let info = app.bundleURL.flatMap({ NSDictionary(contentsOf: $0.appendingPathComponent("Contents/Info.plist")) }) else { return false }
            return (info["DMTitleID"] as? String)?.uppercased() == titleID.uppercased()
        }
    }
}
