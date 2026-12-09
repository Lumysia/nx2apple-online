import NXModel
import OnlineKit

extension LauncherView {
    /// Presence sends a game's name and version from the library, and friends' games are named from it.
    func connectOnlineLibrary() {
        let library = library, loc = loc
        OnlineLibrary.lookup = { titleID in
            guard let game = library.games.first(where: { $0.titleID.uppercased() == titleID }) else { return nil }
            return OnlineGameInfo(titleID: game.titleID, name: game.ownName(loc.lang), version: game.playVersion ?? "")
        }
    }
}
