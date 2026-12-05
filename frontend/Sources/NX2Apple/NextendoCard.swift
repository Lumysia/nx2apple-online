import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

/// Settings > Library > Online play: the Nextendo account, the games that play online, and the client ID for a player's own application.
struct NextendoCard: View {
    @ObservedObject var library: GameLibrary
    @ObservedObject private var session = NextendoSession.shared
    @EnvironmentObject var loc: Localizer
    @State private var enabled = NextendoSession.shared.games.enabled

    private func nextendoText(_ key: String) -> String { NextendoText.string(key, loc.lang.code) }

    private var games: [LibraryGame] {
        var seen = Set<String>()
        return library.games.filter { seen.insert(NextendoGames.key($0.titleID)).inserted }
            .sorted { $0.displayName(loc.lang).localizedStandardCompare($1.displayName(loc.lang)) == .orderedAscending }
    }

    var body: some View {
        CardGroup(nextendoText("title"), footnote: nextendoText("note")) {
            CardRow(nextendoText("account"), detail: accountDetail, message: session.notice.map { .warning(NextendoText.notice($0, loc.lang.code)) }) {
                if session.busy {
                    ProgressView().controlSize(.small)
                } else if session.signedIn {
                    Button(nextendoText("signOut")) { Task { await session.signOut() } }
                        .padTarget("nextendo.signOut", scope: "main") { Task { await session.signOut() } }
                } else {
                    Button(nextendoText("signIn")) { signIn() }
                        .padTarget("nextendo.signIn", scope: "main") { signIn() }
                }
            }
            CardDivider()
            if games.isEmpty {
                CardRow(nextendoText("games"), detail: nextendoText("noGames")) { EmptyView() }
            }
            ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                if index > 0 { CardDivider() }
                let key = NextendoGames.key(game.titleID)
                CardRow(game.displayName(loc.lang), detail: NextendoGames.tested[key].map { NextendoText.string("tested", loc.lang.code, $0) } ?? "") {
                    Toggle(game.displayName(loc.lang), isOn: binding(key)).labelsHidden().toggleStyle(LauncherSwitchStyle())
                        .padTarget("nextendo.game." + key, scope: "main") { binding(key).wrappedValue.toggle() }
                }
            }
            CardDivider()
            CardRow(nextendoText("clientID"), detail: nextendoText("clientIDNote")) {
                TextField(session.hasBakedClientID ? "" : "nxc_…", text: $session.clientIDOverride)
                    .textFieldStyle(.roundedBorder).frame(width: 180)
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private var accountDetail: String {
        if session.busy { return nextendoText("working") }
        guard let account = session.account else { return nextendoText("notSignedIn") }
        return account.name.isEmpty ? account.pid : account.name
    }

    private func signIn() { Task { await session.signIn(doneTitle: nextendoText("doneTitle")) } }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding(get: { enabled.contains(key) }, set: { on in
            session.games.set(key, on)
            enabled = session.games.enabled
        })
    }
}

/// Play: a game with online play on starts once its Nextendo session is ready (NextendoSession.launchEnvironment).
@MainActor
enum NextendoLaunch {
    static func start(_ titleID: String, _ go: @escaping ([String: String]) -> Void) {
        guard NextendoSession.shared.games.isEnabled(titleID) else { go([:]); return }
        Task { @MainActor in go(await NextendoSession.shared.launchEnvironment(titleID: titleID)) }
    }
}
