import NXCore
import NXOnline

extension LauncherView {
    /// nx2a-online://refresh/<title ID> on a Mac that opted in (allowRefreshLinks): the Refresh button for that game's Mac app.
    func answerRefreshLinks() {
        OnlineLinkHandler.refresh { titleID in
            guard let game = library.games.first(where: { $0.titleID.uppercased() == titleID && $0.nxnativeMacBuildForRefresh != nil })
            else { return }
            triggerSingleRefresh(game, targets: [BuildTarget.mac])
        }
    }
}
