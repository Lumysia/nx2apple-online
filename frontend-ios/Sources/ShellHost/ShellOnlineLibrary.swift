import Foundation
import OnlineKit
import ShellUI

@MainActor public enum ShellOnlineLibrary {
    private static var read: [URL: (changed: Date?, ids: [String])] = [:]

    static func controlFile(appFolder: URL, frameworkURL: URL?) -> URL? {
        var candidates = [appFolder.appendingPathComponent("control.nacp")]
        if let frameworkURL {
            candidates += [frameworkURL.appendingPathComponent("dm/control.nacp"), frameworkURL.appendingPathComponent("dm/p0/control.nacp")]
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func communicationIDs(appFolder: URL, frameworkURL: URL?) -> [String] {
        guard let file = controlFile(appFolder: appFolder, frameworkURL: frameworkURL) else { return [] }
        let changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let known = read[file], known.changed == changed { return known.ids }
        guard let data = try? Data(contentsOf: file) else { return [] }
        let ids = OnlineTitles.communicationIDs(nacp: data)
        read[file] = (changed, ids)
        return ids
    }

    static func games(_ details: [GameDetail], ids: (String) -> [String], icon: (String) -> URL?) -> [OnlineGameInfo] {
        details.map { OnlineGameInfo(titleID: $0.game.id, name: $0.game.title, version: $0.game.version, communicationIDs: ids($0.game.id), icon: icon($0.game.id)) }
    }

    public static func publish(_ details: [GameDetail], ids: (String) -> [String], icon: (String) -> URL?) {
        let games = games(details, ids: ids, icon: icon)
        let byID = Dictionary(games.map { ($0.titleID, $0) }, uniquingKeysWith: { first, _ in first })
        OnlineLibrary.lookup = { byID[$0.uppercased()] }
        OnlineLibrary.all = { games }
    }
}

extension ShellHostModel {
    func publishOnlineLibrary() {
        let entries = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ShellOnlineLibrary.publish(details, ids: { [self] id in
            ShellOnlineLibrary.communicationIDs(appFolder: appFolder(for: id), frameworkURL: entries[id]?.frameworkURL)
        }, icon: { entries[$0]?.iconURL })
    }
}
