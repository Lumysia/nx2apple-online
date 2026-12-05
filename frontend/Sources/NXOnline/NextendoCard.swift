import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

/// A game of the library, as the online card lists it.
package struct OnlineGame: Equatable {
    package var titleID: String
    package var name: String

    package init(titleID: String, name: String) {
        self.titleID = titleID
        self.name = name
    }
}

/// Settings > Library > Online play: the Nextendo account, the games that play online, and the client ID for a player's own application.
package struct NextendoCard: View {
    @ObservedObject private var session = NextendoSession.shared
    @EnvironmentObject private var loc: Localizer
    @State private var enabled = NextendoSession.shared.games.enabled
    private let games: [OnlineGame]

    /// `games`: the library's, one row per title ID, by name.
    package init(games: [OnlineGame]) {
        var seen = Set<String>()
        self.games = games.filter { seen.insert(NextendoGames.key($0.titleID)).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    package var body: some View {
        CardGroup(loc.t("nextendo.title"), footnote: loc.t("nextendo.note")) {
            CardRow(loc.t("nextendo.account"), detail: accountDetail, message: session.notice.map { .warning(loc.nextendo($0)) }) {
                if session.busy {
                    ProgressView().controlSize(.small)
                } else if session.signedIn {
                    Button(loc.t("nextendo.signOut")) { Task { await session.signOut() } }
                        .padTarget("nextendo.signOut", scope: "main") { Task { await session.signOut() } }
                } else {
                    Button(loc.t("nextendo.signIn")) { signIn() }
                        .padTarget("nextendo.signIn", scope: "main") { signIn() }
                }
            }
            CardDivider()
            if games.isEmpty {
                CardRow(loc.t("nextendo.games"), detail: loc.t("nextendo.noGames")) { EmptyView() }
            }
            ForEach(Array(games.enumerated()), id: \.element.titleID) { index, game in
                if index > 0 { CardDivider() }
                let key = NextendoGames.key(game.titleID)
                CardRow(game.name, detail: NextendoGames.tested[key].map { String(format: loc.t("nextendo.tested"), $0) } ?? "") {
                    Toggle(game.name, isOn: binding(key)).labelsHidden().toggleStyle(LauncherSwitchStyle())
                        .padTarget("nextendo.game." + key, scope: "main") { binding(key).wrappedValue.toggle() }
                }
            }
            CardDivider()
            CardRow(loc.t("nextendo.clientID"), detail: loc.t("nextendo.clientIDNote")) {
                TextField(session.hasBakedClientID ? "" : "nxc_…", text: $session.clientIDOverride)
                    .textFieldStyle(.roundedBorder).frame(width: 180)
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private var accountDetail: String {
        if session.busy { return loc.t("nextendo.working") }
        guard let account = session.account else { return loc.t("nextendo.notSignedIn") }
        let name = account.name.isEmpty ? account.pid : account.name
        return session.server.isNextendo ? name : "\(name) · \(session.server.name)"
    }

    private func signIn() { Task { await session.signIn(doneTitle: loc.t("nextendo.doneTitle")) } }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding(get: { enabled.contains(key) }, set: { on in
            session.games.set(key, on)
            enabled = session.games.enabled
        })
    }
}

/// Play: a game with online play on starts once its Nextendo session is ready (NextendoSession.launchEnvironment).
@MainActor
package enum NextendoLaunch {
    package static func start(_ titleID: String, _ go: @escaping ([String: String]) -> Void) {
        guard NextendoSession.shared.games.isEnabled(titleID) else { go([:]); return }
        Task { @MainActor in go(await NextendoSession.shared.launchEnvironment(titleID: titleID)) }
    }
}

extension Localizer {
    /// What a Nextendo notice says, in the launcher's language.
    func nextendo(_ notice: NextendoNotice) -> String {
        switch notice {
        case .noClientID: return t("nextendo.error.noClientID")
        case .signedOut: return t("nextendo.error.signedOut")
        case .cancelled: return t("nextendo.error.cancelled")
        case .listener: return t("nextendo.error.listener")
        case .expired: return t("nextendo.error.expired")
        case .scope: return t("nextendo.error.scope")
        case .network: return t("nextendo.error.network")
        case .http(let what): return String(format: t("nextendo.error.http"), what)
        case .refused(let why): return String(format: t("nextendo.error.refused"), why)
        case .notAllowed(.unverified): return t("nextendo.reason.unverified")
        case .notAllowed(.discordUnlinked): return t("nextendo.reason.discordUnlinked")
        case .notAllowed(.suspended): return t("nextendo.reason.suspended")
        case .notAllowed(.disabled): return t("nextendo.reason.disabled")
        case .notAllowed(.elsewhere): return t("nextendo.reason.elsewhere")
        case .notAllowed(.unknown): return t("nextendo.reason.unknown")
        }
    }
}
