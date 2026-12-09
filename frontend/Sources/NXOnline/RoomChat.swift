import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct RoomChatThread: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject var p2p: P2PFriends
    let room: OnlineRoom
    @EnvironmentObject private var loc: Localizer
    @State private var draft = ""
    @State private var failed = false
    @FocusState private var typing: Bool

    static let counterFrom = P2PFriends.roomLineLimit - 64

    private var messages: [ChatMessage] { room.chatMessages }
    private var bytes: Int { draft.trimmingCharacters(in: .whitespacesAndNewlines).utf8.count }
    private var tooLong: Bool { bytes > P2PFriends.roomLineLimit }
    private var canSend: Bool { bytes > 0 && !tooLong }
    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(DS.Color.separator).frame(height: 1)
            conversation
            if tooLong {
                DSRowMessageView(.error(loc.t("online.rooms.chat.tooLong")))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, DS.Space.l).padding(.top, DS.Space.s)
            } else if failed {
                DSRowMessageView(.warning(p2p.chatError ?? loc.t("online.rooms.chat.failed")))
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, DS.Space.l).padding(.top, DS.Space.s)
            }
            composer
        }
        .onAppear {
            typing = true
            RoomChatSeen.shared.read(room)
        }
        .onChange(of: room.lines.last?.id) { _ in RoomChatSeen.shared.read(room) }
    }

    private var header: some View {
        HStack(spacing: DS.Space.s) {
            RoomChatIcon(size: 36)
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(loc.t("online.rooms.chat.title")).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Text(String(format: loc.t("friends.groups.count"), String(room.everyone.count))).font(DS.Font.callout)
                    .foregroundStyle(DS.Color.textSecondary).lineLimit(1)
            }
            Spacer(minLength: DS.Space.s)
            if let owned = OnlineLibrary.owned(for: room.titleID) {
                Button { OnlineLinks.play?(owned.titleID) } label: {
                    Label(String(format: loc.t("online.rooms.playOwned"), owned.name), systemImage: "play.fill")
                }
                .buttonStyle(LauncherSecondaryButtonStyle())
                .padTarget("rooms.chat.play", scope: "main") { OnlineLinks.play?(owned.titleID) }
            } else {
                Text(needed).font(DS.Font.callout).foregroundStyle(DS.Color.statusWarning)
                    .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.s)
    }

    private var needed: String {
        let host = friends.list.friends.first { $0.presence.room == room.link }
        let name = host.map { OnlineLibrary.name(of: $0.presence) } ?? ""
        return name.isEmpty ? loc.t("online.rooms.needsAGame") : String(format: loc.t("online.rooms.needsGame"), name)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Space.xs) {
                    if messages.isEmpty {
                        Text(loc.t("online.rooms.chat.empty"))
                            .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.top, DS.Space.xl)
                    }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        ChatBubble(message: message, person: message.author, sender: name(of: message.author),
                                   showsSender: !message.mine && (index == 0 || messages[index - 1].author != message.author),
                                   p2p: p2p, locale: locale).id(message.id)
                    }
                }
                .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.m)
            }
            .onAppear { scrollToEnd(proxy, animated: false) }
            .onChange(of: messages.last?.id) { _ in scrollToEnd(proxy, animated: true) }
        }
    }

    private func name(of author: String) -> String {
        room.everyone.first { $0.person == author }.map { $0.name.isEmpty ? "…" : $0.name }
            ?? friends.player(person: author)?.displayName ?? author
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let id = messages.last?.id else { return }
        if animated {
            withAnimation(.easeOut(duration: DS.Motion.standard)) { proxy.scrollTo(id, anchor: .bottom) }
        } else {
            proxy.scrollTo(id, anchor: .bottom)
        }
    }

    private var composer: some View {
        HStack(spacing: DS.Space.s) {
            HStack(spacing: DS.Space.xs) {
                TextField(loc.t("online.rooms.chat.placeholder"), text: $draft)
                    .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                    .focused($typing)
                    .onSubmit(say)
                    .accessibilityLabel(loc.t("online.rooms.chat.placeholder"))
                    .accessibilityHint(loc.t("online.rooms.chat.returnSends"))
                if bytes >= Self.counterFrom {
                    Text(String(P2PFriends.roomLineLimit - bytes)).font(DS.Font.footnote).monospacedDigit()
                        .foregroundStyle(tooLong ? DS.Color.statusError : DS.Color.textTertiary)
                        .accessibilityLabel(String(format: loc.t("online.rooms.chat.left"), String(max(P2PFriends.roomLineLimit - bytes, 0))))
                }
            }
            .padding(.horizontal, DS.Space.s).frame(height: LauncherControl.height)
            .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(tooLong ? DS.Color.statusError : typing ? DS.Color.accent : DS.Color.separator))
            .padTarget("rooms.chat.field", scope: "main", radius: DS.Radius.chip) { typing = true }
            Button(action: say) {
                Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(DS.Color.accentOn)
                    .frame(width: 30, height: 30).background(DS.Color.accent, in: Circle())
            }
            .buttonStyle(.plain).launcherHover(enabled: canSend)
            .disabled(!canSend).opacity(canSend ? 1 : 0.4)
            .help(loc.t("friends.chat.send")).accessibilityLabel(loc.t("friends.chat.send"))
            .padTarget("rooms.chat.send", scope: "main", enabled: canSend, activate: say)
        }
        .padding(DS.Space.l)
    }

    private func say() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !tooLong else { return }
        draft = ""
        failed = false
        Task {
            if !(await p2p.say(text)) {
                failed = true
                if draft.isEmpty { draft = text }
            }
            typing = true
        }
    }
}

struct RoomChatIcon: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "person.2.fill").font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(DS.Color.accentOn)
            .frame(width: size, height: size)
            .background(DS.Color.accent, in: Circle())
            .accessibilityHidden(true)
    }
}

/// The room's newest line as one short preview: "Name: text".
enum RoomChatPreview {
    @MainActor static func text(_ room: OnlineRoom, loc: Localizer) -> String {
        guard let line = room.lines.last else { return loc.t("online.rooms.chat.empty") }
        let name = line.slot == room.me?.slot ? loc.t("online.rooms.you") : (line.name.isEmpty ? "…" : line.name)
        return "\(name): \(line.text)"
    }
}

/// The sheet's way into the room chat: newest line and unread count; opens the conversation on the Friends page.
struct RoomChatButton: View {
    let room: OnlineRoom
    @ObservedObject private var seen = RoomChatSeen.shared
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        let unread = seen.unreadCount(room)
        Button(action: open) {
            HStack(spacing: DS.Space.s) {
                RoomChatIcon(size: 28)
                VStack(alignment: .leading, spacing: DS.Space.xxs) {
                    Text(loc.t("online.rooms.chat.title")).font(unread > 0 ? DS.Font.bodyStrong : DS.Font.body)
                        .foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                    Text(RoomChatPreview.text(room, loc: loc)).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                }
                Spacer(minLength: DS.Space.xs)
                CountBadge(count: unread)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(DS.Color.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).launcherHover()
        .accessibilityLabel(loc.t("online.rooms.chat.title"))
        .accessibilityValue(unread > 0 ? loc.t("online.rooms.chat.unread") : "")
        .padTarget("rooms.chat.open", scope: "main", activate: open)
    }

    private func open() { OnlineNavigation.shared.openChat(with: OnlineRoom.chatConversation) }
}
