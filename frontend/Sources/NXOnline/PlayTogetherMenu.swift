import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

/// Play together for a conversation (a friend or a group), the same in a chat's header and on a friend's page: invite to the
/// room the player is in, or open a room for a game and invite.
struct PlayTogetherMenu: View {
    @ObservedObject var p2p: P2PFriends
    let conversation: String
    var failed: (String) -> Void = { _ in }
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus
    @Environment(\.launcherDropdownHost) private var dropdowns
    @State private var menu = UUID()

    var body: some View {
        let choices = p2p.playTogetherChoices
        if !choices.isEmpty {
            Button(action: open) { Label(loc.t("friends.groups.playTogether"), systemImage: "person.2.fill") }
                .buttonStyle(LauncherSecondaryButtonStyle())
                .disabled(p2p.roomBusy)
                .anchorPreference(key: LauncherDropdownAnchorKey.self, value: .bounds) { [menu: $0] }
                .padTarget("chat.play", scope: "main", enabled: !p2p.roomBusy, activate: open)
        }
    }

    private func label(_ choice: PlayTogetherChoice) -> String {
        switch choice {
        case .invite(let room):
            let game = OnlineLibrary.owned(for: room.titleID)?.name ?? ""
            return String(format: loc.t("friends.groups.inviteRoom"), game.isEmpty ? loc.t("online.rooms.title") : game)
        case .host(let game):
            return String(format: loc.t("friends.groups.openRoom"), game.name)
        }
    }

    private func open() {
        let choices = p2p.playTogetherChoices
        let options = choices.enumerated().map { (value: String($0.offset), label: label($0.element)) }
        dropdowns?.request = LauncherDropdownRequest(id: menu, options: options, selection: "", label: loc.t("friends.groups.playTogether")) { value in
            dropdowns?.close(); pad.scope = "main"
            guard let index = Int(value), choices.indices.contains(index) else { return }
            let conversation = conversation
            Task {
                if !(await p2p.playTogether(choices[index], in: conversation)), let notice = p2p.notice { failed(loc.online(notice)) }
            }
        }
    }
}
