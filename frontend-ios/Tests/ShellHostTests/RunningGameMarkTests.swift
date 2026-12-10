import Foundation
import Testing
@testable import ShellHost

@MainActor
struct RunningGameMarkTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("running-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aGameInPlayIsMarkedUntilItEnds() throws {
        let documents = try folder()
        let start = Date(timeIntervalSince1970: 1_000_000)
        let heartbeat = RunningGameHeartbeat(documents: documents)
        #expect(RunningGameMark.read(in: documents) == nil)
        heartbeat.started(titleID: "0100A3D008C5C000", game: "Scarlet", now: start)
        let mark = try #require(RunningGameMark.read(in: documents))
        #expect(mark.titleID == "0100A3D008C5C000")
        #expect(mark.game == "Scarlet")
        #expect(mark.running(at: start.addingTimeInterval(60)))
        heartbeat.renew(now: start.addingTimeInterval(300))
        #expect(try #require(RunningGameMark.read(in: documents)).running(at: start.addingTimeInterval(330)))
        heartbeat.ended()
        #expect(RunningGameMark.read(in: documents) == nil)
    }

    @Test func aMarkLeftByAnAppThatStoppedIsNotAGameRunning() {
        let mark = RunningGameMark(titleID: "0100A3D008C5C000", game: "Scarlet", heartbeat: Date(timeIntervalSince1970: 1_000_000))
        #expect(!mark.running(at: Date(timeIntervalSince1970: 1_000_000 + RunningGameMark.stale + 1)))
    }
}
