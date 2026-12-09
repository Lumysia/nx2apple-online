import Foundation
import OnlineKit
import ShellUI

public enum ShellOnlineLibrary {
    static func controlFile(appFolder: URL, frameworkURL: URL?) -> URL? {
        var candidates = [appFolder.appendingPathComponent("control.nacp")]
        if let frameworkURL {
            candidates += [frameworkURL.appendingPathComponent("dm/control.nacp"), frameworkURL.appendingPathComponent("dm/p0/control.nacp")]
        }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func communicationIDs(appFolder: URL, frameworkURL: URL?) -> [String] {
        guard let file = controlFile(appFolder: appFolder, frameworkURL: frameworkURL), let data = try? Data(contentsOf: file) else { return [] }
        return OnlineTitles.communicationIDs(nacp: data)
    }

    static func games(_ details: [GameDetail], ids: (String) -> [String]) -> [OnlineGameInfo] {
        details.map { OnlineGameInfo(titleID: $0.game.id, name: $0.game.title, version: $0.game.version, communicationIDs: ids($0.game.id)) }
    }

    @MainActor public static func publish(_ details: [GameDetail], ids: (String) -> [String]) {
        let games = games(details, ids: ids)
        let byID = Dictionary(games.map { ($0.titleID, $0) }, uniquingKeysWith: { first, _ in first })
        OnlineLibrary.lookup = { byID[$0.uppercased()] }
        OnlineLibrary.all = { games }
    }
}

extension ShellHostModel {
    func publishOnlineLibrary() {
        let entries = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ShellOnlineLibrary.publish(details) { [self] id in
            ShellOnlineLibrary.communicationIDs(appFolder: appFolder(for: id), frameworkURL: entries[id]?.frameworkURL)
        }
    }
}
