import Foundation
import NXCore
import OnlineKit

/// The cloud file a game's save syncs with, named the way the game itself names it from `DM_SAVE_SYNC_USERS`.
package enum CloudSaveFile {
    /// nil when the slot's save does not sync (its profile plays on this device only).
    package static func path(folder: String, titleID: String, slot: Int, environment: [String: String]) -> String? {
        let dir = CloudSaveSync.titleFolder(folder: folder, titleID: titleID)
        guard let name = SaveSyncUsers.fileName(slot: slot, value: environment[SaveSyncUsers.key],
                                                slotName: AccountUsersRegistry.cloudArchiveName(slot: slot), in: URL(fileURLWithPath: dir)) else { return nil }
        return CloudSaveSync.saveFile(folder: folder, titleID: titleID, slot: slot, name: name)
    }

    /// The cloud file's name the next start of the game at `app` syncs with, for a look at the folder outside a start
    /// (`environment`: `nextStart`, read on the main actor).
    package static func name(folder: String, titleID: String, slot: Int, app: String, environment: [String: String]) -> String {
        let named = SaveEngines.forApp(app, titleID: titleID) is DmSaveEngine ? environment : [:]
        let path = self.path(folder: folder, titleID: titleID, slot: slot, environment: named)
        return path.map { ($0 as NSString).lastPathComponent } ?? AccountUsersRegistry.cloudArchiveName(slot: slot)
    }

    /// The environment the next start of a game gets from the online profiles.
    @MainActor package static var nextStart: [String: String] { OnlineProfiles.shared.launchEnvironment() }

    /// The players' cloud file names the next start gets, so the check before it looks for the file the game will sync.
    @MainActor package static var nextStartNames: [String: String] { nextStart.filter { $0.key == SaveSyncUsers.key } }
}
