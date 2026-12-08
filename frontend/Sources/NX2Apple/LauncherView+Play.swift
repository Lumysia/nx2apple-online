import SwiftUI
import NXModel
import NXOnline

extension LauncherView {
    /// Play: a ready Mac game opens its room sheet (play together, or play offline from there); anything else does the
    /// game's own primary action (build, open on a device).
    func play(_ game: LibraryGame) {
        guard game.primary == .play, game.isReady else { primaryAction(game); return }
        if page != .library || library.selectedID != game.id { showInLibrary(game.id) }
        PlayRequests.shared.ask(game.titleID)
    }
}
