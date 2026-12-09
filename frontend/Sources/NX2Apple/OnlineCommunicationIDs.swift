import BurrowModel
import Foundation
import NXCore
import OnlineKit

/// The local communication ids of each library game (who it plays with online), read once from the game's own control data in
/// the background, the way its names are (`TitleNameLookup`), and kept beside the library.
@MainActor
final class OnlineCommunicationIDs {
    static let shared = OnlineCommunicationIDs()

    private var ids: [String: [String]]
    private var tried: Set<String> = []
    private let file: URL
    private static let queue = DispatchQueue(label: "nx2apple.communication-ids", qos: .utility)

    init(file: URL = AppFolders.data().appendingPathComponent("communication-ids.json")) {
        self.file = file
        ids = (try? JSONDecoder().decode([String: [String]].self, from: Data(contentsOf: file))) ?? [:]
    }

    func of(_ titleID: String) -> [String] { ids[titleID.uppercased()] ?? [] }

    /// Reads the ids of the games that have none yet, one after another off the main thread.
    func fill(_ games: [LibraryGame], keys: String) {
        let wanted = games.filter { ids[$0.titleID.uppercased()] == nil && !$0.titleID.hasPrefix("/") && tried.insert($0.titleID.uppercased()).inserted }
        guard !wanted.isEmpty else { return }
        Self.queue.async { [weak self] in
            for game in wanted {
                guard let nacp = Self.control(of: game, keys: keys) else { continue }
                let found = OnlineTitles.communicationIDs(nacp: nacp)
                guard !found.isEmpty else { continue }
                DispatchQueue.main.async { self?.keep(found, for: game.titleID) }
            }
        }
    }

    private func keep(_ found: [String], for titleID: String) {
        ids[titleID.uppercased()] = found
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(ids).write(to: file, options: .atomic)
    }

    nonisolated private static func control(of game: LibraryGame, keys: String) -> Data? {
        if let leftover = TitleNameLookup.leftoverControl(for: game), let data = try? Data(contentsOf: leftover) { return data }
        if let nup = TitleNameLookup.nupFile(of: game), let data = TitleNameLookup.readNupControl(at: nup) { return data }
        guard let package = TitleNameLookup.packageFile(of: game) else { return nil }
        let tid = UInt64(game.titleID, radix: 16)
        for candidate in TitleNameLookup.candidateKeys(of: game, fallbackKeys: keys) {
            if let data = PackageControl.read(package: package, keysFile: candidate, titleID: tid) { return data }
        }
        return nil
    }
}
