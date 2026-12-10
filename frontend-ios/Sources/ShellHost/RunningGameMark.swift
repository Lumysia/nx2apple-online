import Foundation

/// Documents/game-running.json while a game runs: its title and a heartbeat the app renews while it is in the foreground.
/// Tools on a Mac read it over the app's data container to tell whether installing now would end a game in play;
/// a missing file or a heartbeat older than `stale` means no game is running.
public struct RunningGameMark: Codable, Equatable, Sendable {
    public static let fileName = "game-running.json"
    public static let beat: TimeInterval = 30
    public static let stale: TimeInterval = 120

    public var titleID: String
    public var game: String
    public var heartbeat: Double

    public init(titleID: String, game: String, heartbeat: Date) {
        self.titleID = titleID
        self.game = game
        self.heartbeat = heartbeat.timeIntervalSince1970
    }

    public func running(at now: Date) -> Bool {
        now.timeIntervalSince1970 - heartbeat < Self.stale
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

/// Keeps the mark for the game being played: written at start, renewed every `beat`, removed when the game ends.
@MainActor public final class RunningGameHeartbeat {
    public static let shared = RunningGameHeartbeat()

    private let documents: URL
    private var mark: RunningGameMark?
    private var timer: Timer?

    public init(documents: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]) {
        self.documents = documents
    }

    public func started(titleID: String, game: String, now: Date = Date()) {
        mark = RunningGameMark(titleID: titleID, game: game, heartbeat: now)
        mark?.write(in: documents)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: RunningGameMark.beat, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.renew() }
        }
    }

    public func renew(now: Date = Date()) {
        guard var mark else { return }
        mark.heartbeat = now.timeIntervalSince1970
        self.mark = mark
        mark.write(in: documents)
    }

    public func ended() {
        timer?.invalidate()
        timer = nil
        mark = nil
        RunningGameMark.clear(in: documents)
    }
}
