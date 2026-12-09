import Foundation
import OnlineKit
import ShellUI
import Testing
@testable import ShellHost

@MainActor struct ShellOnlineLibraryTests {
    private func nacp(_ ids: [UInt64]) -> Data {
        var data = Data(count: 0x4000)
        for (slot, id) in ids.enumerated() {
            for i in 0..<8 { data[0x30B0 + slot * 8 + i] = UInt8((id >> (UInt64(i) * 8)) & 0xFF) }
        }
        return data
    }

    @Test func violetOnThisDeviceMatchesAScarletRoomThroughItsControlData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("online-lib-\(UUID().uuidString)")
        let violet = root.appendingPathComponent("01008F6008C5E000", isDirectory: true)
        let framework = root.appendingPathComponent("DmGame01008F6008C5E000.framework", isDirectory: true)
        try FileManager.default.createDirectory(at: framework.appendingPathComponent("dm"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: violet, withIntermediateDirectories: true)
        try nacp([0x01008F6008C5E000, 0x0100A3D008C5C000]).write(to: framework.appendingPathComponent("dm/control.nacp"))
        defer { try? FileManager.default.removeItem(at: root) }

        let ids = ShellOnlineLibrary.communicationIDs(appFolder: violet, frameworkURL: framework)
        #expect(ids == ["01008F6008C5E000", "0100A3D008C5C000"])
        #expect(ShellOnlineLibrary.communicationIDs(appFolder: violet, frameworkURL: nil).isEmpty)

        let saved = (OnlineLibrary.lookup, OnlineLibrary.all)
        defer { OnlineLibrary.lookup = saved.0; OnlineLibrary.all = saved.1 }
        let tile = GameTile(id: "01008F6008C5E000", title: "Pokémon Violet", version: "3.0.1")
        let icon = URL(fileURLWithPath: "/games/violet/icon.png")
        ShellOnlineLibrary.publish([GameDetail(game: tile)], ids: { _ in ids }, icon: { _ in icon })
        #expect(OnlineLibrary.game("01008f6008c5e000")?.communicationIDs == ids)
        #expect(OnlineLibrary.game("01008f6008c5e000")?.icon == icon, "an invite card draws the game's own icon")
        #expect(OnlineLibrary.all().map(\.titleID) == ["01008F6008C5E000"])
        let room = OnlineRoom(titleID: "0100A3D008C5C000", code: "K7P4", hosting: false, players: 2)
        #expect(room.isFor("01008F6008C5E000"), "a Scarlet room is for Violet when Violet's control data names Scarlet")
    }

    @Test func whatTheLibraryReadsIsWhatPresenceSends() async throws {
        let box = try Sandbox()
        let saved = (OnlineLibrary.lookup, OnlineLibrary.all)
        defer { OnlineLibrary.lookup = saved.0; OnlineLibrary.all = saved.1 }
        OnlineLibrary.lookup = { _ in nil }
        let model = ShellHostModel(config: box.config(), shellSettings: ShellSettingsStore(defaults: TestDefaults.make("t-presence")))
        for _ in 0..<200 where model.details.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
        let game = try #require(model.details.first { $0.id == Fixtures.orbit }?.game)
        let sent = OnlinePresence.playing(Fixtures.orbit)
        #expect(!game.title.isEmpty)
        #expect(sent.game == game.title, "the game the shell lists is named in what friends see")
        #expect(sent.version == game.version)
    }
}
