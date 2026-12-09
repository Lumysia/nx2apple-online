import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct ChatThread: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    private let person: String
    private let games: [OnlineGame]
    @EnvironmentObject private var loc: Localizer
    @Environment(\.launcherDropdownHost) private var dropdowns
    @EnvironmentObject private var pad: PadFocus
    @State private var playMenu = UUID()
    @State private var editing: ChatMessage?
    @State private var asking: Ask?

    private enum Ask: Equatable {
        case deleteForEveryone(ChatMessage)
        case clear
    }
    @State private var draft = ""
    @State private var sending = false
    @State private var picking = false
    @State private var dropping = false
    @State private var problem: String?
    @State private var loadingEarlier = false
    @FocusState private var typing: Bool

    static let filesPerMessage = 16

    init(friends: OnlineFriends, person: String, games: [OnlineGame] = []) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.person = person
        self.games = games
    }

    private var group: ChatGroup? { p2p.group(person) }
    private var player: OnlinePlayer? { group == nil ? friends.player(person: person) : nil }
    private var name: String { group?.name ?? player?.displayName ?? loc.t("friends.chat.someone") }
    private var writable: Bool { group?.canWrite ?? true }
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
            if let asking { question(asking) }
            if writable {
                if let editing { editBar(editing) }
                composer
            } else {
                Text(loc.t("friends.groups.readOnly")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .frame(maxWidth: .infinity).padding(DS.Space.l)
            }
        }
        .overlay { if dropping { dropHint } }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropping, perform: drop)
        .onAppear { typing = true }
        .task { await p2p.openChat(with: person) }
        .onDisappear { p2p.closeChat(with: person) }
    }

    @ViewBuilder private var header: some View {
        if let group { groupHeader(group) } else { personHeader }
    }

    private func groupHeader(_ group: ChatGroup) -> some View {
        HStack(spacing: DS.Space.s) {
            Button(action: openGroup) {
                HStack(spacing: DS.Space.s) {
                    GroupAvatar(group: group, size: 36)
                    VStack(alignment: .leading, spacing: DS.Space.xxs) {
                        Text(group.name).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                        Text(String(format: loc.t("friends.groups.count"), String(group.members))).font(DS.Font.callout)
                            .foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).launcherHover()
            .help(loc.t("friends.groups.details")).accessibilityLabel(String(format: loc.t("friends.groups.detailsFor"), group.name))
            .padTarget("chat.group", scope: "main", activate: openGroup)
            Spacer(minLength: DS.Space.s)
            if group.canWrite && !playOptions.isEmpty {
                Button(action: openPlayMenu) { Label(loc.t("friends.groups.playTogether"), systemImage: "person.2.fill") }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .anchorPreference(key: LauncherDropdownAnchorKey.self, value: .bounds) { [playMenu: $0] }
                    .padTarget("chat.play", scope: "main", activate: openPlayMenu)
            }
            moreMenu
        }
        .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.s)
    }

    private func openGroup() { OnlineNavigation.shared.groupPage = person }

    private var playOptions: [(value: String, label: String)] {
        var options: [(value: String, label: String)] = []
        if let room = p2p.invitableRoom {
            let game = games.first { $0.titleID.uppercased() == room.titleID.uppercased() }?.name ?? room.titleID
            options.append((value: "invite", label: String(format: loc.t("friends.groups.inviteRoom"), game)))
        } else if p2p.room == nil {
            options += games.map { (value: "host:" + $0.titleID, label: String(format: loc.t("friends.groups.openRoom"), $0.name)) }
        }
        return options
    }

    private func openPlayMenu() {
        dropdowns?.request = LauncherDropdownRequest(id: playMenu, options: playOptions, selection: "", label: loc.t("friends.groups.playTogether")) { value in
            dropdowns?.close(); pad.scope = "main"
            play(value)
        }
    }

    private func play(_ value: String) {
        let conversation = person
        Task {
            if value.hasPrefix("host:") {
                let titleID = String(value.dropFirst(5))
                let game = games.first { $0.titleID == titleID }?.name ?? ""
                guard await p2p.hostRoom(titleID: titleID, game: game) else {
                    if let notice = p2p.notice { problem = loc.online(notice) }
                    return
                }
                if let room = p2p.invitableRoom { _ = await p2p.send(room.link, to: conversation) }
                OnlineLinks.play?(titleID.uppercased())
                return
            }
            if let room = p2p.invitableRoom { _ = await p2p.send(room.link, to: conversation) }
        }
    }

    private var personHeader: some View {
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
            if let player, let room = p2p.joinableRoom(of: player) {
                Button(loc.t("online.rooms.friendJoin")) { join(room) }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .disabled(p2p.roomBusy)
                    .padTarget("chat.join", scope: "main", enabled: !p2p.roomBusy) { join(room) }
            }
            moreMenu
        }
        .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.s)
    }

    private var moreMenu: some View {
        DSOverflowMenu(label: loc.t("friends.chat.more"), options: [(value: "clear", label: loc.t("friends.chat.clear"))],
                       padID: "chat.more", destructiveValues: ["clear"]) { _ in asking = .clear }
    }

    @ViewBuilder private func question(_ ask: Ask) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            switch ask {
            case .deleteForEveryone(let message):
                DSRowMessageView(.warning(loc.t("friends.chat.deleteAsk")))
                DSSheetConfirmButtons(cancelTitle: loc.t("online.friends.cancel"), confirmTitle: loc.t("friends.chat.deleteForEveryone"),
                                      role: .destructive, scope: "main", cancel: { asking = nil }) {
                    asking = nil
                    Task { await p2p.deleteForEveryone(message, in: person) }
                }
            case .clear:
                DSRowMessageView(.warning(loc.t("friends.chat.clearAsk")))
                DSSheetConfirmButtons(cancelTitle: loc.t("online.friends.cancel"), confirmTitle: loc.t("friends.chat.clear"),
                                      role: .destructive, scope: "main", cancel: { asking = nil }) {
                    asking = nil
                    Task { await p2p.clearConversation(person) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.Space.l).padding(.top, DS.Space.s)
    }

    private func editBar(_ message: ChatMessage) -> some View {
        HStack(spacing: DS.Space.s) {
            Image(systemName: "pencil").font(.system(size: 12, weight: .semibold)).foregroundStyle(DS.Color.accent)
            VStack(alignment: .leading, spacing: DS.Space.xxs) {
                Text(loc.t("friends.chat.editing")).font(DS.Font.footnote.weight(.semibold)).foregroundStyle(DS.Color.textPrimary)
                Text(message.text).font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
            }
            Spacer(minLength: DS.Space.s)
            Button(action: cancelEditing) { Image(systemName: "xmark") }
                .buttonStyle(LauncherIconButtonStyle(size: 24))
                .help(loc.t("online.friends.cancel")).accessibilityLabel(loc.t("online.friends.cancel"))
                .padTarget("chat.edit.cancel", scope: "main", activate: cancelEditing)
        }
        .padding(.horizontal, DS.Space.l).padding(.top, DS.Space.s)
    }

    private func startEditing(_ message: ChatMessage) {
        asking = nil
        editing = message
        draft = message.text
        typing = true
    }

    private func cancelEditing() {
        editing = nil
        draft = ""
    }

    private func actions(for message: ChatMessage) -> ChatBubble.Actions {
        ChatBubble.Actions(
            edit: message.canChange && !message.text.isEmpty && writable ? { startEditing(message) } : nil,
            deleteForMe: { Task { await p2p.deleteForMe([message], in: person) } },
            deleteForEveryone: message.canChange ? { asking = .deleteForEveryone(message) } : nil)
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
                        ChatBubble(message: message, person: group == nil ? person : message.author, sender: author(of: message),
                                   showsSender: group != nil && !message.mine && (index == 0 || messages[index - 1].author != message.author),
                                   p2p: p2p, locale: locale, actions: actions(for: message)).id(message.id)
                    }
                }
                .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.m)
            }
            .onAppear { scrollToEnd(proxy, animated: false) }
            .onChange(of: messages.last?.id) { _ in scrollToEnd(proxy, animated: true) }
        }
    }

    private func author(of message: ChatMessage) -> String {
        guard group != nil else { return name }
        if message.mine { return loc.t("friends.groups.you") }
        return friends.player(person: message.author)?.displayName ?? loc.t("friends.chat.someone")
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
                .onExitCommand { if editing != nil { cancelEditing() } }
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
        if let message = editing {
            Task {
                if await p2p.edit(message, to: text.trimmingCharacters(in: .whitespacesAndNewlines), in: person) {
                    editing = nil
                    if draft == text { draft = "" }
                }
                sending = false
                typing = true
            }
            return
        }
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

extension ChatMessage.Delivery {
    var textKey: String {
        switch self {
        case .waiting: "friends.chat.notDelivered"
        case .held: "friends.chat.held"
        case .delivered: "friends.chat.delivered"
        }
    }
}

struct ChatBubble: View {
    let message: ChatMessage
    let person: String
    let sender: String
    var showsSender = false
    let p2p: P2PFriends
    let locale: Locale
    var actions = Actions()
    @EnvironmentObject private var loc: Localizer

    struct Actions {
        var edit: (() -> Void)?
        var deleteForMe: (() -> Void)?
        var deleteForEveryone: (() -> Void)?
    }

    var body: some View {
        HStack(spacing: 0) {
            if message.mine { Spacer(minLength: 72) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: DS.Space.xxs) {
                if showsSender {
                    Text(sender).font(DS.Font.footnote.weight(.semibold)).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                        .padding(.horizontal, DS.Space.xxs).padding(.top, DS.Space.xs)
                }
                if message.retracted {
                    Label(loc.t("friends.chat.deleted"), systemImage: "nosign").font(DS.Font.callout.italic())
                        .foregroundStyle(DS.Color.textTertiary)
                        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(DS.Color.separator))
                } else {
                    content
                }
                footer
            }
            .contextMenu {
                if let edit = actions.edit { Button(loc.t("friends.chat.edit"), action: edit) }
                if let deleteForMe = actions.deleteForMe { Button(loc.t("friends.chat.deleteForMe"), action: deleteForMe) }
                if let deleteForEveryone = actions.deleteForEveryone {
                    Button(loc.t("friends.chat.deleteForEveryone"), role: .destructive, action: deleteForEveryone)
                }
            }
            if !message.mine { Spacer(minLength: 72) }
        }
    }

    @ViewBuilder private var content: some View {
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
        if !message.mine, let room = ChatInvite.room(in: message.text), !p2p.inRoom(link: room) {
            Button { Task { await OnlineLinks.join(room, friends: p2p) } } label: {
                Label(loc.t("friends.chat.joinRoom"), systemImage: "person.2.fill")
            }
            .buttonStyle(LauncherSecondaryButtonStyle())
            .disabled(p2p.roomBusy)
            .padTarget("chat.invite." + message.id, scope: "main", enabled: !p2p.roomBusy) { Task { await OnlineLinks.join(room, friends: p2p) } }
        }
    }

    private var footer: some View {
        HStack(spacing: DS.Space.xxs) {
            Text(message.sent.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
                .font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
            if message.edited != nil && !message.retracted {
                Text(loc.t("friends.chat.edited")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
            }
            if message.mine {
                Image(systemName: message.delivery.symbol)
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(DS.Color.textTertiary)
                    .help(loc.t(message.delivery.textKey))
                    .accessibilityLabel(loc.t(message.delivery.textKey))
            }
        }
    }
}

enum ChatInvite {
    static func room(in text: String) -> String? {
        text.split(whereSeparator: \.isWhitespace).map(String.init).first { OnlineRoom.read($0) != nil && $0.lowercased().hasPrefix("nx2a-online://room/") }
    }
}
