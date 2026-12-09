import NXCore
import NXOnline

extension LauncherView {
    /// nx2a-online://refresh/<title ID> on a Mac that opted in (allowRefreshLinks): the Refresh button for that game's Mac app.
    func answerRefreshLinks() {
        OnlineLinkHandler.refresh { titleID in
            guard let game = library.games.first(where: { $0.titleID.uppercased() == titleID }) else {
                OnlineLinkHandler.note("refresh link: \(titleID) is not in the library"); return
            }
            guard game.nxnativeMacBuildForRefresh != nil else {
                OnlineLinkHandler.note("refresh link: \(titleID) has no Mac build to refresh"); return
            }
            OnlineLinkHandler.note("refresh link: refreshing the Mac build of \(titleID)")
            triggerSingleRefresh(game, targets: [BuildTarget.mac], startNow: true)
        }
    }
}
