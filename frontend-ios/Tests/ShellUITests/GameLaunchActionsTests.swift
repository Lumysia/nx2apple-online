import SwiftUI
import Testing
@testable import ShellUI

struct GameLaunchActionsTests {
    @Test func onlyAPlayableGameOffersPlayingOnline() {
        #expect(GameLaunchActions.playsOnline(.playable))
        for state: GameState in [.needsGameData, .needsDataUpdate(), .needsAppUpdate,
                                 .joiningGameData(percent: 40, doneSize: "1 GB", totalSize: "2 GB")] {
            #expect(!GameLaunchActions.playsOnline(state), "a game that can't be played shows only what fixes it")
        }
    }

    @MainActor @Test func aPlayableGameOpensThePlayPanelAndDoesNotStartAtOnce() {
        var panel: GameTile?
        var started = 0
        let game = GameTile(id: "g", title: "G", state: .playable)
        GameLaunchActions.start(game, panel: Binding(get: { panel }, set: { panel = $0 }), direct: { started += 1 })
        #expect(panel == game)
        #expect(started == 0, "Play offline lives in the Play panel only")
    }

    @MainActor @Test func aGameThatCannotPlayOnlineStartsDirectlyWithoutThePanel() {
        for state: GameState in [.needsGameData, .needsAppUpdate] {
            var panel: GameTile?
            var started = 0
            GameLaunchActions.start(GameTile(id: "g", title: "G", state: state), panel: Binding(get: { panel }, set: { panel = $0 }), direct: { started += 1 })
            #expect(panel == nil)
            #expect(started == 1)
        }
    }
}
