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
}
