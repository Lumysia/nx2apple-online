import NextendoKit
import SwiftUI

private func nextendoText(_ key: String) -> String { NextendoText.string(key, NextendoText.systemLanguage()) }

/// Settings: the Nextendo account and the client ID for a player's own application.
struct NextendoAccountSection: View {
    @ObservedObject private var session = NextendoSession.shared

    var body: some View {
        Section {
            LabeledContent {
                if session.busy {
                    ProgressView()
                } else if session.signedIn {
                    Button(nextendoText("signOut"), role: .destructive) { Task { await session.signOut() } }
                        .accessibilityIdentifier("shellSettings.nextendo.signOut")
                        .shellTarget("shs.nextendo.signOut") { Task { await session.signOut() } }
                } else {
                    Button(nextendoText("signIn")) { signIn() }
                        .accessibilityIdentifier("shellSettings.nextendo.signIn")
                        .shellTarget("shs.nextendo.signIn", action: signIn)
                }
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nextendoText("account"))
                        Text(accountDetail).font(.footnote).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "globe")
                }
                .labelStyle(SettingsRowLabelStyle())
            }
            LabeledContent(nextendoText("clientID")) {
                TextField(session.hasBakedClientID ? "" : "nxc_…", text: $session.clientIDOverride)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
            }
        } header: {
            Text(nextendoText("title"))
        } footer: {
            Text(session.notice.map { NextendoText.notice($0, NextendoText.systemLanguage()) } ?? nextendoText("note"))
        }
    }

    private var accountDetail: String {
        if session.busy { return nextendoText("working") }
        guard let account = session.account else { return nextendoText("notSignedIn") }
        return account.name.isEmpty ? account.pid : account.name
    }

    private func signIn() { Task { await session.signIn(doneTitle: nextendoText("doneTitle")) } }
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
                Text(nextendoText("title"))
                if let version = NextendoGames.tested[NextendoGames.key(titleID)] {
                    Text(NextendoText.string("tested", NextendoText.systemLanguage(), version)).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(NativeCreamToggleStyle())
        .accessibilityIdentifier("set.nextendo.online")
        .shellTarget("set.nextendo.online") { on.toggle(); NextendoSession.shared.games.set(titleID, on) }
        .onAppear { on = NextendoSession.shared.games.isEnabled(titleID) }
        if native {
            Section { toggle } header: { Text(NextendoText.service) } footer: { Text(nextendoText("gamesNote")) }
        } else {
            SettingsGroup(title: NextendoText.service) { toggle }
        }
    }
}
