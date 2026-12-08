import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct AddFriendCards: View {
    @ObservedObject var friends: OnlineFriends
    @EnvironmentObject private var loc: Localizer
    @State private var code = ""
    @State private var looking = false
    @State private var found: FoundPlayer?
    @State private var sent: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xl) {
        Text(loc.t("friends.add.note")).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        CardGroup(loc.t("friends.add.paste")) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                Text(loc.t("online.friends.addNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DS.Space.s) {
                    OnlineField(placeholder: "XXXX-XXXX-XXXX-XXXX", text: $code, label: loc.t("online.friends.code"), onSubmit: submit)
                    Button(loc.t(isLink ? "online.friends.send" : "friends.add.find"), action: submit)
                        .disabled(entered.isEmpty || looking || friends.p2p.busy)
                        .padTarget("friends.send", scope: "main", activate: submit)
                        .launcherRowControls()
                }
                if looking {
                    HStack(spacing: DS.Space.s) {
                        ProgressView().controlSize(.small)
                        Text(loc.t("friends.add.looking")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    }
                } else if let found {
                    foundRow(found)
                } else if let notice = friends.notice {
                    DSRowMessageView(.warning(loc.online(notice)))
                } else if let sent {
                    DSRowMessageView(.success(String(format: loc.t("friends.add.sent"), sent)))
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
        }
        .onChange(of: code) { value in
            guard !value.isEmpty else { return }
            found = nil
            sent = nil
            if friends.notice != nil { friends.dismissNotice() }
        }
        CardGroup(loc.t("friends.add.yours"), footnote: loc.t("friends.add.yoursNote")) {
            PlayerRow(name: friends.me?.displayName ?? "", detail: friends.me?.friendCode ?? "", code: true) {
                CopyButton(id: "friends.copyCode", title: loc.t("friends.add.copyCode"), copiedTitle: loc.t("online.friends.copied"), action: copyCode)
                    .disabled(friends.me?.friendCode.isEmpty ?? true)
                    .padTarget("friends.copyCode", scope: "main", activate: copyCode)
                CopyButton(id: "friends.copy", title: loc.t("online.friends.copy"), copiedTitle: loc.t("online.friends.copied"), action: copyInvite)
                    .disabled(friends.invite.isEmpty)
                    .padTarget("friends.copy", scope: "main", activate: copyInvite)
            }
        }
        }
    }

    private func foundRow(_ player: FoundPlayer) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text(loc.t("friends.add.foundNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: DS.Space.s) {
                FriendAvatar(url: nil, name: player.name, color: AvatarAnimals.color(forKey: player.person),
                             emoji: player.animal.flatMap(AvatarAnimals.emoji), size: 40)
                Text(player.name).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Spacer(minLength: DS.Space.s)
                Button(loc.t("online.friends.cancel")) { found = nil }
                    .padTarget("friends.found.cancel", scope: "main") { found = nil }
                Button(loc.t("online.friends.send")) { request(player) }
                    .disabled(friends.p2p.busy)
                    .padTarget("friends.found.send", scope: "main") { request(player) }
            }
        }
    }

    private var entered: String { code.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isLink: Bool { entered.contains("://") }

    private func submit() {
        let text = entered
        guard !text.isEmpty, !looking else { return }
        sent = nil
        found = nil
        if isLink {
            Task { if await friends.sendRequest(text) { code = "" } }
            return
        }
        looking = true
        Task {
            let player = await friends.p2p.findPlayer(code: text)
            looking = false
            guard entered == text else { return }
            found = player
        }
    }

    private func request(_ player: FoundPlayer) {
        Task {
            guard await friends.p2p.sendRequest(to: player) else { return }
            code = ""
            found = nil
            sent = player.name
        }
    }

    private func copyCode() {
        guard let code = friends.me?.friendCode, !code.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        CopyFeedback.shared.flash("friends.copyCode")
    }

    private func copyInvite() {
        guard !friends.invite.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(friends.invite, forType: .string)
        CopyFeedback.shared.flash("friends.copy")
    }
}
