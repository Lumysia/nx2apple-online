import OnlineKit
import SwiftUI

struct AddFriendView: View {
    @ObservedObject var friends: OnlineFriends
    @State private var code = ""

    private var canSend: Bool { !code.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    TextField("nx2a-online://friend/…", text: $code)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                        .onSubmit(send)
                        .accessibilityIdentifier("friends.code")
                    Button(ShellStrings.text("Send request"), action: send)
                        .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black).controlSize(.small)
                        .disabled(!canSend)
                        .accessibilityIdentifier("friends.send")
                        .shellTarget("onl.friends.send", enabled: canSend, radius: ShellFocusTarget.capsule, action: send)
                }
            } header: {
                Text(ShellStrings.text("Add a friend"))
            } footer: {
                Text(friends.notice?.text ?? ShellStrings.text("Paste the invite link a friend sent you."))
            }

            if let invite = URL(string: friends.invite), !friends.invite.isEmpty {
                Section {
                    ShareLink(item: invite) {
                        Label(ShellStrings.text("Share invite link"), systemImage: "square.and.arrow.up").labelStyle(SettingsRowLabelStyle())
                    }
                    .accessibilityIdentifier("friends.share")
                    if let friendCode = friends.me?.friendCode {
                        LabeledContent(ShellStrings.text("Friend code")) {
                            Text(verbatim: friendCode).monospacedDigit().textSelection(.enabled)
                        }
                    }
                }
            }

            if !friends.list.sent.isEmpty {
                Section(ShellStrings.text("Sent requests")) {
                    ForEach(friends.list.sent) { player in
                        FriendLine(player: player, detail: ShellStrings.text("Waiting for an answer"), friends: friends)
                    }
                }
            }
        }
        .onlineForm()
        .onlineTitle(ShellStrings.text("Add a friend"))
    }

    private func send() {
        guard canSend else { return }
        Task { if await friends.sendRequest(code) { code = "" } }
    }
}

struct BlockedPlayersView: View {
    @ObservedObject var friends: OnlineFriends

    var body: some View {
        Form {
            Section {
                ForEach(friends.blocked) { player in
                    FriendLine(player: player, detail: player.friendCode, code: true, friends: friends) {
                        Button(ShellStrings.text("Unblock")) { Task { await friends.perform(.unblock, on: player) } }
                            .buttonStyle(.bordered).controlSize(.small)
                            .accessibilityIdentifier("friends.unblock.\(player.key.tag)")
                            .shellTarget("onl.friends.unblock.\(player.key.tag)", radius: ShellFocusTarget.capsule) {
                                Task { await friends.perform(.unblock, on: player) }
                            }
                    }
                }
            }
        }
        .onlineForm()
        .onlineTitle(ShellStrings.text("Blocked players"))
        .overlay {
            if friends.blocked.isEmpty {
                ContentUnavailableView(ShellStrings.text("Nobody is blocked."), systemImage: "nosign")
            }
        }
    }
}
