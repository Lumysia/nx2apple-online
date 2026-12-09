import Foundation
import NXCore
import NXModel
import OnlineKit

extension LauncherView {
    /// Presence sends a game's name, version and the games it plays with from the library; friends' games are named from it,
    /// and rooms match the games that share a local communication id.
    func connectOnlineLibrary() {
        let library = library, loc = loc, ids = OnlineCommunicationIDs.shared
        func info(_ game: LibraryGame) -> OnlineGameInfo {
            if ids.of(game.titleID).isEmpty { ids.fill([game], keys: library.keysFile()) }
            let icon = [BannerCache.nacpIconFile(game.titleID), BannerCache.iconFile(game.titleID)].compactMap { $0 }
                .first { FileManager.default.fileExists(atPath: $0.path) }
            return OnlineGameInfo(titleID: game.titleID, name: game.ownName(loc.lang), version: game.playVersion ?? "", communicationIDs: ids.of(game.titleID),
                                  icon: icon)
        }
        OnlineLibrary.lookup = { titleID in library.games.first { $0.titleID.uppercased() == titleID }.map(info) }
        OnlineLibrary.all = { library.games.map(info) }
        AvatarAnimals.word = { word in loc.t("online.avatar.word." + word) }
        AvatarAnimals.namePattern = { loc.t("online.avatar.madeUp") }
    }
}
