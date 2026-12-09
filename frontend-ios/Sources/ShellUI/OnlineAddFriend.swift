import BurrowModel
import OnlineKit
import SwiftUI

struct AddFriendView: View {
    @ObservedObject var friends: OnlineFriends
    @State private var code = ""
    @State private var looking = false
    @State private var found: (code: String, player: FoundPerson)?
    @State private var sentTo: String?

    private var typed: String { code.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isLink: Bool { typed.contains("://") }
    private var canGo: Bool { !typed.isEmpty && !looking }
    private var shown: FoundPerson? { found.flatMap { $0.code == typed ? $0.player : nil } }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 10) {
                    TextField(String("XXXX-XXXX-XXXX-XXXX"), text: $code)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .keyboardType(.asciiCapable)
                        .textInputAutocapitalization(.characters)
                        #endif
                        .onSubmit(go)
                        .onChange(of: code) { _, new in if !new.isEmpty { sentTo = nil } }
                        .accessibilityIdentifier("friends.code")
                    Button(isLink ? ShellStrings.text("Send request") : ShellStrings.text("Find"), action: go)
                        .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black).controlSize(.small)
                        .disabled(!canGo)
                        .accessibilityIdentifier("friends.send")
                        .shellTarget("onl.friends.send", enabled: canGo, radius: ShellFocusTarget.capsule, action: go)
                }
                if looking {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text(ShellStrings.text("Looking for the player with this code…")).foregroundStyle(.secondary)
                    }
                } else if let player = shown {
                    foundRow(player)
                }
            } header: {
                Text(ShellStrings.text("Add a friend"))
            } footer: {
                Text(footer)
            }

            if let invite = URL(string: friends.invite), !friends.invite.isEmpty {
                Section {
                    if let friendCode = friends.me?.friendCode {
                        LabeledContent(ShellStrings.text("Friend code")) {
                            Text(verbatim: friendCode).font(.body.monospaced()).onTapGesture { copy(friendCode) }
                        }
                        CopyButton(id: "friends.copyCode", title: ShellStrings.text("Copy code"), copiedTitle: ShellStrings.text("Copied")) {
                            copy(friendCode)
                        }
                        .accessibilityIdentifier("friends.copyCode")
                        .shellTarget("onl.friends.copyCode") { copy(friendCode) }
                    }
                    ShareLink(item: invite) {
                        Label(ShellStrings.text("Share invite link"), systemImage: "square.and.arrow.up").labelStyle(SettingsRowLabelStyle())
                    }
                    .accessibilityIdentifier("friends.share")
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

    private var footer: String {
        if shown != nil { return ShellStrings.text("Is this who you want to add? Only send the request if you know them.") }
        if let sentTo { return ShellStrings.text("Request sent to \(sentTo).") }
        return friends.notice?.text ?? ShellStrings.text("Type the friend code a friend gave you, or paste their invite link.")
    }

    @ViewBuilder
    private func foundRow(_ player: FoundPerson) -> some View {
        HStack(spacing: 12) {
            picture(player)
            Text(player.name).font(.headline).lineLimit(1)
            Spacer(minLength: 8)
            Button(ShellStrings.text("Cancel")) { found = nil }
                .buttonStyle(.bordered).controlSize(.small)
                .accessibilityIdentifier("friends.found.cancel")
                .shellTarget("onl.friends.found.cancel", radius: ShellFocusTarget.capsule) { found = nil }
            Button(ShellStrings.text("Send request")) { send(player) }
                .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black).controlSize(.small)
                .accessibilityIdentifier("friends.found.send")
                .shellTarget("onl.friends.found.send", radius: ShellFocusTarget.capsule) { send(player) }
        }
        .accessibilityIdentifier("friends.found")
    }

    @ViewBuilder
    private func picture(_ player: FoundPerson) -> some View {
        let color = Look.color(forKey: player.person)
        if let animal = Self.animal(player) {
            ProfilePicture(image: nil, animal: animal, color: color, size: 44)
        } else {
            Text(verbatim: player.name.first.map { String($0).uppercased() } ?? "?")
                .font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color(profileHex: color) ?? ShellPalette.muted, in: Circle())
                .accessibilityHidden(true)
        }
    }

    static func animal(_ player: FoundPerson) -> String? {
        guard let chosen = player.preset?.lowercased() else { return nil }
        return Look.animals.first { $0.name.lowercased() == chosen }?.name
    }

    private func go() {
        guard canGo else { return }
        let text = typed
        sentTo = nil
        if isLink {
            Task { if await friends.sendRequest(text) { code = "" } }
            return
        }
        looking = true
        found = nil
        Task {
            let player = await friends.p2p.findPerson(code: text)
            looking = false
            found = player.map { (text, $0) }
        }
    }

    private func send(_ player: FoundPerson) {
        Task {
            guard await friends.p2p.sendRequest(to: player) else { return }
            found = nil
            code = ""
            sentTo = player.name
        }
    }

    private func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #endif
        CopyFeedback.shared.flash("friends.copyCode")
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
                            .accessibilityIdentifier("friends.unblock.\(player.id)")
                            .shellTarget("onl.friends.unblock.\(player.id)", radius: ShellFocusTarget.capsule) {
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
