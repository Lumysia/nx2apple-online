import Foundation
import Testing
@testable import ShellHost

@MainActor
struct RunningGameMarkTests {
    @Test func aGameSessionIsMarkedWithItsProcessUntilItEnds() throws {
        let documents = FileManager.default.temporaryDirectory.appendingPathComponent("running-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        let session = RunningGameSession(documents: documents, pid: 4242)
        #expect(RunningGameMark.read(in: documents) == nil)
        session.started(titleID: "0100A3D008C5C000", game: "Scarlet")
        #expect(RunningGameMark.read(in: documents) == RunningGameMark(titleID: "0100A3D008C5C000", game: "Scarlet", pid: 4242))
        session.ended()
        #expect(RunningGameMark.read(in: documents) == nil)
    }
}
