import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct ChatConversation: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    private let person: String
    @EnvironmentObject private var loc: Localizer
    @State private var draft = ""
    @State private var sending = false
    @State private var picking = false
    @State private var dropping = false
    @State private var problem: String?
    @State private var loadingEarlier = false
    @FocusState private var typing: Bool

    static let filesPerMessage = 16

    init(friends: OnlineFriends, person: String) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.person = person
    }

    private var player: OnlinePlayer? { friends.player(person: person) }
    private var name: String { player?.displayName ?? loc.t("friends.chat.someone") }
    private var messages: [ChatMessage] { p2p.messages(with: person) }
    private var canSend: Bool { !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(DS.Color.separator).frame(height: 1)
            conversation
            if let message = problem ?? p2p.chatError {
                DSRowMessageView(.warning(message))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DS.Space.l).padding(.top, DS.Space.s)
            }
            composer
        }
        .overlay { if dropping { dropHint } }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropping, perform: drop)
        .onAppear { typing = true }
        .task { await p2p.openChat(with: person) }
        .onDisappear { p2p.closeChat(with: person) }
    }

    private var header: some View {
        HStack(spacing: DS.Space.s) {
            Button(action: openProfile) {
                HStack(spacing: DS.Space.s) {
                    if let player {
                        FriendAvatar(player, friends: friends, status: player.presence.status, size: 36)
                    } else {
                        FriendAvatar(url: nil, name: name, color: AvatarAnimals.color(forKey: person), size: 36)
                    }
                    VStack(alignment: .leading, spacing: DS.Space.xxs) {
                        Text(name).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                        if let player {
                            Text(loc.presence(player.presence)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).launcherHover(enabled: player != nil)
            .disabled(player == nil)
            .help(loc.t("friends.profile.open")).accessibilityLabel(String(format: loc.t("friends.profile.openFor"), name))
            .padTarget("chat.profile", scope: "main", enabled: player != nil, activate: openProfile)
            Spacer(minLength: DS.Space.s)
            if let room = player?.presence.room, p2p.room?.link != room {
                Button(loc.t("nextendo.rooms.friendJoin")) { join(room) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("chat.join", scope: "main") { join(room) }
            }
        }
        .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.s)
    }

    private func openProfile() {
        if let player { OnlineNavigation.shared.openProfile(player) }
    }

    private func join(_ room: String) {
        Task { await OnlineLinks.join(room, friends: p2p) }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Space.xs) {
                    if p2p.hasEarlier(with: person) {
                        Button(loc.t("friends.chat.loadEarlier"), action: loadEarlier)
                            .buttonStyle(DSSecondaryButtonStyle())
                            .disabled(loadingEarlier)
                            .padTarget("chat.earlier", scope: "main", enabled: !loadingEarlier, activate: loadEarlier)
                            .frame(maxWidth: .infinity)
                    }
                    if messages.isEmpty {
                        Text(String(format: loc.t("friends.chat.empty"), name))
                            .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.top, DS.Space.xl)
                    }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        if index == 0 || !Calendar.current.isDate(messages[index - 1].sent, inSameDayAs: message.sent) {
                            Text(day(message.sent)).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
                                .frame(maxWidth: .infinity).padding(.vertical, DS.Space.xs)
                        }
                        ChatBubble(message: message, person: person, sender: name, p2p: p2p, locale: locale).id(message.id)
                    }
                }
                .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.m)
            }
            .onAppear { scrollToEnd(proxy, animated: false) }
            .onChange(of: messages.last?.id) { _ in scrollToEnd(proxy, animated: true) }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let id = messages.last?.id else { return }
        if animated {
            withAnimation(.easeOut(duration: DS.Motion.standard)) { proxy.scrollTo(id, anchor: .bottom) }
        } else {
            proxy.scrollTo(id, anchor: .bottom)
        }
    }

    private func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return loc.t("friends.chat.today") }
        if Calendar.current.isDateInYesterday(date) { return loc.t("friends.chat.yesterday") }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale))
    }

    private var composer: some View {
        HStack(spacing: DS.Space.s) {
            Menu {
                Button(loc.t("friends.chat.chooseFiles"), action: chooseFiles)
                Button(loc.t("friends.chat.screenshots")) { picking = true }
            } label: {
                Image(systemName: "paperclip").font(.system(size: 16, weight: .medium))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .frame(width: LauncherControl.height, height: LauncherControl.height)
            .disabled(sending)
            .help(loc.t("friends.chat.attach")).accessibilityLabel(loc.t("friends.chat.attach"))
            .padTarget("chat.attach", scope: "main", enabled: !sending, activate: chooseFiles)
            .popover(isPresented: $picking, arrowEdge: .top) {
                ScreenshotPicker(pick: { url in picking = false; sendFiles([url]) }, close: { picking = false })
                    .environmentObject(loc)
            }
            TextField(loc.t("friends.chat.placeholder"), text: $draft)
                .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                .padding(.horizontal, DS.Space.s).frame(height: LauncherControl.height)
                .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(typing ? DS.Color.accent : DS.Color.separator))
                .focused($typing)
                .onSubmit(send)
                .accessibilityLabel(loc.t("friends.chat.placeholder"))
                .padTarget("chat.field", scope: "main", radius: DS.Radius.chip) { typing = true }
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(DS.Color.accentOn)
                    .frame(width: 30, height: 30).background(DS.Color.accent, in: Circle())
            }
            .buttonStyle(.plain).launcherHover(enabled: canSend)
            .disabled(!canSend).opacity(canSend ? 1 : 0.4)
            .help(loc.t("friends.chat.send")).accessibilityLabel(loc.t("friends.chat.send"))
            .padTarget("chat.send", scope: "main", enabled: canSend, activate: send)
        }
        .padding(DS.Space.l)
    }

    private var dropHint: some View {
        ZStack {
            DS.Color.background.opacity(0.85)
            RoundedRectangle(cornerRadius: DS.Radius.sheet).strokeBorder(DS.Color.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .padding(DS.Space.m)
            Label(String(format: loc.t("friends.chat.drop"), name), systemImage: "paperclip")
                .font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
        }
        .allowsHitTesting(false)
    }

    private func loadEarlier() {
        guard !loadingEarlier else { return }
        loadingEarlier = true
        Task {
            await p2p.loadEarlier(with: person)
            loadingEarlier = false
        }
    }

    private func send() {
        guard canSend else { return }
        let text = draft
        sending = true
        problem = nil
        Task {
            if await p2p.send(text, to: person), draft == text { draft = "" }
            sending = false
            typing = true
        }
    }

    private func sendFiles(_ urls: [URL]) {
        guard !sending else { return }
        let files = urls.filter { !$0.hasDirectoryPath }
        guard !files.isEmpty else { problem = loc.t("friends.chat.noFolders"); return }
        guard files.count <= Self.filesPerMessage else {
            problem = String(format: loc.t("friends.chat.tooMany"), String(Self.filesPerMessage))
            return
        }
        let caption = draft
        sending = true
        problem = nil
        Task {
            if await p2p.send(files: files, caption: caption, to: person), draft == caption { draft = "" }
            sending = false
        }
    }

    private func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        sendFiles(panel.urls)
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        let files = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !files.isEmpty else { return false }
        let group = DispatchGroup()
        let collected = DroppedFiles()
        for provider in files {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                if let url = (item as? Data).flatMap({ URL(dataRepresentation: $0, relativeTo: nil) }) ?? (item as? URL) { collected.add(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) { sendFiles(collected.urls) }
        return true
    }
}

final class DroppedFiles: @unchecked Sendable {
    private let lock = NSLock()
    private var found: [URL] = []

    func add(_ url: URL) {
        lock.lock()
        found.append(url)
        lock.unlock()
    }

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return found
    }
}

struct ChatBubble: View {
    let message: ChatMessage
    let person: String
    let sender: String
    let p2p: P2PFriends
    let locale: Locale
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 0) {
            if message.mine { Spacer(minLength: 72) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: DS.Space.xxs) {
                ForEach(message.attachments) { attachment in
                    ChatAttachmentView(attachment: attachment, person: person, sender: message.mine ? nil : sender, p2p: p2p)
                }
                if !message.text.isEmpty {
                    Text(message.text).font(DS.Font.body)
                        .foregroundStyle(message.mine ? DS.Color.accentOn : DS.Color.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
                        .background(message.mine ? DS.Color.accent : DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
                }
                if !message.mine, let room = ChatInvite.room(in: message.text), p2p.room?.link != room {
                    Button { Task { await OnlineLinks.join(room, friends: p2p) } } label: {
                        Label(loc.t("friends.chat.joinRoom"), systemImage: "person.2.fill")
                    }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("chat.invite." + message.id, scope: "main") { Task { await OnlineLinks.join(room, friends: p2p) } }
                }
                HStack(spacing: DS.Space.xxs) {
                    Text(message.sent.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
                        .font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
                    if message.mine {
                        Image(systemName: message.delivered ? "checkmark" : "clock")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(DS.Color.textTertiary)
                            .help(loc.t(message.delivered ? "friends.chat.delivered" : "friends.chat.notDelivered"))
                            .accessibilityLabel(loc.t(message.delivered ? "friends.chat.delivered" : "friends.chat.notDelivered"))
                    }
                }
            }
            if !message.mine { Spacer(minLength: 72) }
        }
    }
}

enum ChatInvite {
    static func room(in text: String) -> String? {
        text.split(whereSeparator: \.isWhitespace).map(String.init).first { OnlineRoom.read($0) != nil && $0.lowercased().hasPrefix("nx2a-online://room/") }
    }
}
