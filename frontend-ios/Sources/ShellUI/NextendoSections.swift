import NextendoKit
import SwiftUI

/// Settings: the Nextendo account and the client ID for a player's own application.
struct NextendoAccountSection: View {
    @ObservedObject private var session = NextendoSession.shared

    var body: some View {
        Section {
            LabeledContent {
                if session.busy {
                    ProgressView()
                } else if session.signedIn {
                    Button(ShellStrings.text("Sign out"), role: .destructive) { Task { await session.signOut() } }
                        .accessibilityIdentifier("shellSettings.nextendo.signOut")
                        .shellTarget("shs.nextendo.signOut") { Task { await session.signOut() } }
                } else {
                    Button(ShellStrings.text("Sign in")) { signIn() }
                        .accessibilityIdentifier("shellSettings.nextendo.signIn")
                        .shellTarget("shs.nextendo.signIn", action: signIn)
                }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ShellStrings.text("Nextendo account"))
                        Text(accountDetail).font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "globe")
                }
                .labelStyle(SettingsRowLabelStyle())
            }
            LabeledContent(ShellStrings.text("Client ID")) {
                TextField(session.hasBakedClientID ? "" : "nxc_…", text: $session.clientIDOverride)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
            }
        } header: {
            Text(ShellStrings.text("Online play"))
        } footer: {
            Text(session.notice.map(\.text) ?? ShellStrings.text("Plays games online through Nextendo Network, a community service with its own accounts. You sign in on Nextendo's own page, and the app never sees your password. The account needs a verified e-mail address and a linked Discord account."))
        }
    }

    private var accountDetail: String {
        if session.busy { return ShellStrings.text("Waiting for Nextendo…") }
        guard let account = session.account else { return ShellStrings.text("Not signed in") }
        let name = account.name.isEmpty ? account.pid : account.name
        return session.server.isNextendo ? name : "\(name) · \(session.server.name)"
    }

    private func signIn() { Task { await session.signIn(doneTitle: ShellStrings.text("Signed in to Nextendo. You can go back to the app.")) } }
}

/// A game's page: whether it plays online.
struct NextendoGameSection: View {
    let titleID: String
    let native: Bool
    @State private var on = false

    var body: some View {
        let toggle = Toggle(isOn: Binding(get: { on }, set: { value in
            NextendoSession.shared.games.set(titleID, value)
            on = value
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ShellStrings.text("Online play"))
                if let version = NextendoGames.tested[NextendoGames.key(titleID)] {
                    Text(ShellStrings.text("Tested online with version \(version)")).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(NativeCreamToggleStyle())
        .accessibilityIdentifier("set.nextendo.online")
        .shellTarget("set.nextendo.online") { on.toggle(); NextendoSession.shared.games.set(titleID, on) }
        .onAppear { on = NextendoSession.shared.games.isEnabled(titleID) }
        if native {
            Section { toggle } header: { Text(ShellStrings.text("Nextendo Network")) } footer: { Text(ShellStrings.text("A game plays online only when it is on here. Its other settings stay as they are.")) }
        } else {
            SettingsGroup(title: ShellStrings.text("Nextendo Network")) { toggle }
        }
    }
}

extension NextendoNotice {
    /// What the notice says, in the shell's language.
    var text: String {
        switch self {
        case .noClientID: return ShellStrings.text("This build has no Nextendo client ID. Enter one under Client ID.")
        case .signedOut: return ShellStrings.text("Sign in to Nextendo to play online.")
        case .cancelled: return ShellStrings.text("Sign-in cancelled.")
        case .listener: return ShellStrings.text("The app could not receive the sign-in on this Mac or device. Try again.")
        case .expired: return ShellStrings.text("The sign-in has expired. Sign in again.")
        case .scope: return ShellStrings.text("Nextendo refused the game token. Sign in again.")
        case .network: return ShellStrings.text("Nextendo cannot be reached. Check the connection.")
        case .http(let what): return ShellStrings.text("Nextendo answered with an error (\(what)).")
        case .refused(let what): return ShellStrings.text("Nextendo refused the sign-in (\(what)).")
        case .notAllowed(.unverified): return ShellStrings.text("Nextendo needs a verified e-mail address for online play.")
        case .notAllowed(.discordUnlinked): return ShellStrings.text("Nextendo needs a linked Discord account for online play.")
        case .notAllowed(.suspended): return ShellStrings.text("This Nextendo account is suspended.")
        case .notAllowed(.disabled): return ShellStrings.text("Online play is turned off for this Nextendo account.")
        case .notAllowed(.elsewhere): return ShellStrings.text("This Nextendo account is playing online somewhere else.")
        case .notAllowed(.unknown): return ShellStrings.text("Nextendo does not allow online play for this account right now.")
        }
    }
}
