import Foundation

/// Documents/game-running.json while a game session lives in this app process: the game and the process id.
/// Tools on a Mac read it over the app's data container and treat a game as running while that process is alive, so a
/// suspended app with a game open counts and a mark left by a process that ended does not.
public struct RunningGameMark: Codable, Equatable, Sendable {
    public static let fileName = "game-running.json"

    public var titleID: String
    public var game: String
    public var pid: Int32

    public init(titleID: String, game: String, pid: Int32) {
        self.titleID = titleID
        self.game = game
        self.pid = pid
    }

    public static func url(in documents: URL) -> URL { documents.appendingPathComponent(fileName) }

    public static func read(in documents: URL) -> RunningGameMark? {
        guard let data = try? Data(contentsOf: url(in: documents)) else { return nil }
        return try? JSONDecoder().decode(RunningGameMark.self, from: data)
    }

    public func write(in documents: URL) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: Self.url(in: documents), options: .atomic)
    }

    public static func clear(in documents: URL) {
        try? FileManager.default.removeItem(at: url(in: documents))
    }
}

/// Writes the mark when a game starts in this process and removes it when the game ends.
@MainActor public final class RunningGameSession {
    public static let shared = RunningGameSession()

    private let documents: URL
    private let pid: Int32

    public init(documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
                pid: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.documents = documents
        self.pid = pid
    }

    public func started(titleID: String, game: String) {
        RunningGameMark(titleID: titleID, game: game, pid: pid).write(in: documents)
    }

    public func ended() {
        RunningGameMark.clear(in: documents)
    }
}
