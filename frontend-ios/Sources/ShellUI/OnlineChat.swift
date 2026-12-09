import AVFoundation
import AVKit
import CoreTransferable
import ImageIO
import OnlineKit
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

struct OnlineChatView: View {
    let conversation: String
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    var leave: () -> Void
    @State private var draft = ""
    @State private var sending = false
    @State private var problem: String?
    @State private var loadingEarlier = false
    @State private var choosingPhotos = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var choosingScreenshot = false
    @State private var inviting = false
    @State private var showsInfo = false
    @State private var preview: URL?
    @State private var editing: ChatMessage?
    @State private var stashedDraft = ""
    @State private var deleting: ChatMessage?
    @State private var clearing = false
    @FocusState private var typing: Bool

    init(conversation: String, friends: OnlineFriends = .shared, editing: ChatMessage? = nil, leave: @escaping () -> Void = {}) {
        self.conversation = conversation
        self.friends = friends
        self.leave = leave
        p2p = friends.p2p
        _editing = State(initialValue: editing)
        _draft = State(initialValue: editing?.text ?? "")
    }

    private var group: ChatGroup? { p2p.group(conversation) }
    private var player: OnlinePlayer? { friends.player(person: conversation) }
    private var title: String { group?.name ?? player?.displayName ?? ShellStrings.text("Someone") }
    private var messages: [ChatMessage] { p2p.messages(with: conversation) }
    private var canWrite: Bool { group?.canWrite ?? true }
    private var canSend: Bool { canWrite && !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var actions: ChatMessageActions {
        ChatMessageActions(canEdit: canWrite, edit: startEditing, deleteForMe: { message in Task { await p2p.deleteForMe([message], in: conversation) } },
                           deleteForEveryone: { deleting = $0 })
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if p2p.hasEarlier(with: conversation) {
                        Button(ShellStrings.text("Load earlier messages"), action: loadEarlier)
                            .buttonStyle(.bordered)
                            .disabled(loadingEarlier)
                            .padding(.bottom, 8)
                            .accessibilityIdentifier("chat.earlier")
                            .shellTarget("onl.chat.earlier", enabled: !loadingEarlier, radius: ShellFocusTarget.capsule, action: loadEarlier)
                    }
                    if messages.isEmpty { emptyState }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        let previous = index > 0 ? messages[index - 1] : nil
                        let newDay = previous.map { !Calendar.current.isDate($0.sent, inSameDayAs: message.sent) } ?? true
                        if newDay {
                            Text(Self.day(message.sent)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        ChatBubble(message: message, author: author(of: message), showsAuthor: showsAuthor(message, after: previous, newDay: newDay),
                                   conversation: conversation, friends: friends, p2p: p2p, actions: actions, open: { preview = $0 })
                            .id(message.id)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.last?.id) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .bottom) }
            }
        }
        .safeAreaInset(edge: .bottom) { composer }
        .background(ShellPalette.background)
        .onlineTitle(title)
        .onChange(of: messages) { _, current in
            if let editing, current.first(where: { $0.id == editing.id })?.canChange != true { finishEditing() }
        }
        .toolbar {
            ToolbarItem(placement: .principal) { header }
                .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .primaryAction) { moreMenu }
        }
        .confirmationDialog(ShellStrings.text("Delete for everyone?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { message in
            Button(ShellStrings.text("Delete for everyone"), role: .destructive) { Task { await p2p.deleteForEveryone(message, in: conversation) } }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        } message: { _ in
            Text(ShellStrings.text("People who already got it may have kept a copy."))
        }
        .confirmationDialog(ShellStrings.text("Clear this conversation?"), isPresented: $clearing, titleVisibility: .visible) {
            Button(ShellStrings.text("Clear conversation"), role: .destructive) { Task { await p2p.clearConversation(conversation) } }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        } message: {
            Text(ShellStrings.text("It is removed on all your devices. The other people keep their copy."))
        }
        .navigationDestination(isPresented: $showsInfo) {
            if group != nil {
                GroupInfoView(conversation: conversation, friends: friends, leave: leave)
            } else if let player {
                FriendProfileView(friend: player, friends: friends, messages: false)
            }
        }
        .task { await p2p.openChat(with: conversation) }
        .onDisappear { p2p.closeChat(with: conversation) }
        .photosPicker(isPresented: $choosingPhotos, selection: $photoItems, maxSelectionCount: 16,
                      matching: .any(of: [.images, .videos, .livePhotos]), photoLibrary: .shared())
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            photoItems = []
            sendPhotos(items)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { sendImported(urls) }
        }
        .quickLookPreview($preview)
        .sheet(isPresented: $choosingScreenshot) {
            ScreenshotPicker { url in
                choosingScreenshot = false
                sendImported([url])
            }
        }
    }

    private func author(of message: ChatMessage) -> OnlinePlayer? {
        message.mine ? nil : friends.player(person: message.author.isEmpty ? conversation : message.author)
    }

    private func showsAuthor(_ message: ChatMessage, after previous: ChatMessage?, newDay: Bool) -> Bool {
        guard group != nil, !message.mine else { return false }
        guard let previous, !newDay else { return true }
        return previous.mine || previous.author != message.author
    }

    private var header: some View {
        Button { showsInfo = true } label: {
            HStack(spacing: 8) {
                if let group {
                    GroupPicture(key: group.id, size: 32)
                } else {
                    FriendPicture(player: player, friends: friends, size: 32, status: player?.presence.status)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if let group {
                        Text(ShellStrings.text("\(String(group.members)) members")).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    } else if let player {
                        Text(player.statusText).font(.caption2).foregroundStyle(player.presence.status.textColor).lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(group == nil && player == nil)
        .accessibilityLabel(ShellStrings.text("About \(title)"))
        .accessibilityIdentifier("chat.friend")
        .shellTarget("onl.chat.friend", radius: ShellFocusTarget.capsule) { showsInfo = true }
    }

    private var moreMenu: some View {
        Menu {
            Button(role: .destructive) { clearing = true } label: {
                Label(ShellStrings.text("Clear conversation"), systemImage: "trash")
            }
            .disabled(messages.isEmpty)
            .accessibilityIdentifier("chat.clear")
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(ShellStrings.text("More options"))
        .accessibilityIdentifier("chat.more")
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            if let group {
                GroupPicture(key: group.id, size: 84)
            } else {
                FriendPicture(player: player, friends: friends, size: 84, status: player?.presence.status)
            }
            Text(title).font(.title3.weight(.semibold))
            Text(ShellStrings.text("No messages yet. Say hello to \(title)."))
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.top, 48)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let message = problem ?? p2p.chatError {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(ShellPalette.attention)
                    .padding(.horizontal, 6)
            }
            if let editing {
                EditingStrip(message: editing, cancel: finishEditing)
            }
            if canWrite {
                inputBar
            } else {
                Label(ShellStrings.text("You can read this group but not write in it."), systemImage: "lock.fill")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            if editing == nil { composerActions }
            sendField
        }
    }

    private var composerActions: some View {
        HStack(spacing: 10) {
            Menu {
                Button { choosingPhotos = true } label: { Label(ShellStrings.text("Photos and videos"), systemImage: "photo.on.rectangle") }
                    .accessibilityIdentifier("chat.attach.photos")
                Button { importing = true } label: { Label(ShellStrings.text("From Files"), systemImage: "folder") }
                    .accessibilityIdentifier("chat.attach.files")
                Button { choosingScreenshot = true } label: { Label(ShellStrings.text("Recent screenshots"), systemImage: "camera.viewfinder") }
                    .accessibilityIdentifier("chat.attach.screenshots")
            } label: {
                Group {
                    if sending { ProgressView() } else { Image(systemName: "paperclip").font(.system(size: 17, weight: .medium)) }
                }
                .frame(width: 26, height: 26)
            }
            .menuStyle(.button)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .disabled(sending)
            .accessibilityLabel(ShellStrings.text("Attach"))
            .accessibilityIdentifier("chat.attach")
            .shellTarget("onl.chat.attach", enabled: !sending, radius: ShellFocusTarget.capsule) { choosingPhotos = true }
            Button { inviting = true } label: {
                Image(systemName: "shareplay").font(.system(size: 17, weight: .medium)).frame(width: 26, height: 26)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel(ShellStrings.text("Play together"))
            .accessibilityIdentifier("chat.together")
            .shellTarget("onl.chat.together", radius: ShellFocusTarget.capsule) { inviting = true }
            .sheet(isPresented: $inviting) { PlayTogetherInviteSheet(conversation: conversation, friends: friends) }
        }
    }

    private var sendField: some View {
        HStack(spacing: 6) {
            TextField(ShellStrings.text("Write a message"), text: $draft)
                .focused($typing)
                .submitLabel(editing == nil ? .send : .done)
                .onSubmit(send)
                .onKeyPress(.escape) {
                    guard editing != nil else { return .ignored }
                    finishEditing()
                    return .handled
                }
                .accessibilityIdentifier("chat.field")
            Button(action: send) {
                Image(systemName: editing == nil ? "arrow.up.circle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 28))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.black, ShellPalette.cream)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.4)
            .accessibilityLabel(editing == nil ? ShellStrings.text("Send") : ShellStrings.text("Save"))
            .accessibilityIdentifier("chat.send")
            .shellTarget("onl.chat.send", enabled: canSend, radius: ShellFocusTarget.capsule, action: send)
        }
        .padding(.leading, 14).padding(.trailing, 5).padding(.vertical, 5)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func loadEarlier() {
        guard !loadingEarlier else { return }
        loadingEarlier = true
        Task {
            await p2p.loadEarlier(with: conversation)
            loadingEarlier = false
        }
    }

    private func startEditing(_ message: ChatMessage) {
        guard message.canChange else { return }
        if editing == nil { stashedDraft = draft }
        problem = nil
        editing = message
        draft = message.text
        typing = true
    }

    private func finishEditing() {
        guard editing != nil else { return }
        editing = nil
        draft = stashedDraft
        stashedDraft = ""
    }

    private func save(_ message: ChatMessage) {
        let text = draft
        guard text.trimmingCharacters(in: .whitespacesAndNewlines) != message.text else { return finishEditing() }
        sending = true
        Task {
            if await p2p.edit(message, to: text, in: conversation) { finishEditing() }
            sending = false
            typing = true
        }
    }

    private func send() {
        guard canSend else { return }
        if let editing { return save(editing) }
        let text = draft
        sending = true
        problem = nil
        Task {
            if await p2p.send(text, to: conversation), draft == text { draft = "" }
            sending = false
            typing = true
        }
    }

    private func sendPhotos(_ items: [PhotosPickerItem]) {
        guard !sending else { return }
        sending = true
        problem = nil
        Task {
            var files: [URL] = []
            for item in items {
                if let picked = try? await item.loadTransferable(type: PickedFile.self) { files.append(picked.url) }
            }
            if files.count < items.count { problem = ShellStrings.text("Some of these could not be read.") }
            await sendFiles(files)
        }
    }

    private func sendImported(_ urls: [URL]) {
        guard !sending, !urls.isEmpty else { return }
        sending = true
        problem = nil
        Task {
            var files: [URL] = []
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let copy = try? ChatOutbox.copy(url) { files.append(copy) }
            }
            if files.count < urls.count { problem = ShellStrings.text("Some of these could not be read.") }
            await sendFiles(files)
        }
    }

    private func sendFiles(_ files: [URL]) async {
        defer {
            ChatOutbox.clear(files)
            sending = false
        }
        guard !files.isEmpty else { return }
        let caption = draft
        var first = true
        for start in stride(from: 0, to: files.count, by: ChatOutbox.perMessage) {
            let chunk = Array(files[start..<min(start + ChatOutbox.perMessage, files.count)])
            guard await p2p.send(files: chunk, caption: first ? caption : "", to: conversation) else { return }
            if first, draft == caption { draft = "" }
            first = false
        }
    }

    static func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return ShellStrings.text("Today") }
        if Calendar.current.isDateInYesterday(date) { return ShellStrings.text("Yesterday") }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

struct PickedFile: Transferable, Sendable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try PickedFile(url: ChatOutbox.copy($0.file)) }
        FileRepresentation(importedContentType: .image) { try PickedFile(url: ChatOutbox.copy($0.file)) }
        FileRepresentation(importedContentType: .item) { try PickedFile(url: ChatOutbox.copy($0.file)) }
    }
}

enum ChatOutbox {
    static let perMessage = 16

    static func copy(_ file: URL) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chat-out", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = folder.appendingPathComponent(file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: target)
        return target
    }

    static func clear(_ files: [URL]) {
        for file in files { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
    }
}

struct ChatMessageActions {
    var canEdit = false
    var edit: (ChatMessage) -> Void = { _ in }
    var deleteForMe: (ChatMessage) -> Void = { _ in }
    var deleteForEveryone: (ChatMessage) -> Void = { _ in }
    var canDelete = true
}

extension ChatMessage.Delivery {
    var text: String {
        switch self {
        case .waiting: "Not delivered yet"
        case .held: "On its way"
        case .delivered: "Delivered"
        }
    }
}

struct ChatBubble: View {
    let message: ChatMessage
    let author: OnlinePlayer?
    let showsAuthor: Bool
    let conversation: String
    @ObservedObject var friends: OnlineFriends
    @ObservedObject var p2p: P2PFriends
    var actions = ChatMessageActions()
    let open: (URL) -> Void

    private static let corner = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var roomLink: String? {
        message.text.split(whereSeparator: \.isWhitespace).map(String.init).first { $0.hasPrefix("nx2a-online://room/") }
    }

    private var sender: String { author?.displayName ?? ShellStrings.text("Someone") }

    var body: some View {
        HStack(spacing: 0) {
            if message.mine { Spacer(minLength: 56) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: 3) {
                if showsAuthor {
                    HStack(spacing: 6) {
                        FriendPicture(player: author, friends: friends, size: 20)
                        Text(sender).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .padding(.leading, 4).padding(.top, 4)
                }
                content
                    #if os(iOS)
                    .contentShape(.contextMenuPreview, Self.corner)
                    #endif
                    .contextMenu { menu }
                if let link = roomLink, !message.mine, !p2p.inRoom(link: link) {
                    Button { Task { await OnlineLinks.join(link, friends: p2p) } } label: {
                        Label(ShellStrings.text("Join"), systemImage: "shareplay")
                    }
                    .buttonStyle(.bordered)
                    .disabled(p2p.roomBusy)
                    .accessibilityIdentifier("chat.join")
                    .shellTarget("onl.chat.join.\(message.id)", enabled: !p2p.roomBusy, radius: ShellFocusTarget.capsule) { Task { await OnlineLinks.join(link, friends: p2p) } }
                }
                footer
            }
            .frame(maxWidth: 520, alignment: message.mine ? .trailing : .leading)
            if !message.mine { Spacer(minLength: 56) }
        }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: message.mine ? .trailing : .leading, spacing: 3) {
            if message.retracted {
                Label(ShellStrings.text("Message deleted"), systemImage: "nosign")
                    .font(.callout.italic()).foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .overlay(Self.corner.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                    .accessibilityIdentifier("chat.deleted")
            } else {
                ForEach(message.attachments) { attachment in
                    ChatAttachmentView(attachment: attachment, person: message.author.isEmpty ? conversation : message.author, sender: sender,
                                       senderAway: author?.presence.status == .offline && !message.mine, p2p: p2p, open: open)
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .foregroundStyle(message.mine ? Color.black : Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(message.mine ? ShellPalette.cream : Color.white.opacity(0.1), in: Self.corner)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 4) {
            Text(message.sent.formatted(date: .omitted, time: .shortened))
            if message.edited != nil, !message.retracted {
                Text(verbatim: "·")
                Text(ShellStrings.text("edited")).accessibilityIdentifier("chat.edited")
            }
            if message.mine, !message.retracted {
                Image(systemName: message.delivery.symbol)
                    .font(.system(size: 9, weight: .semibold))
                    .accessibilityLabel(ShellStrings.text(String.LocalizationValue(message.delivery.text)))
            }
        }
        .font(.caption2).foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var menu: some View {
        if !message.retracted, !message.text.isEmpty {
            Button(action: copy) { Label(ShellStrings.text("Copy"), systemImage: "doc.on.doc") }
        }
        if message.canChange, actions.canEdit {
            Button { actions.edit(message) } label: { Label(ShellStrings.text("Edit"), systemImage: "pencil") }
                .accessibilityIdentifier("chat.menu.edit")
        }
        if actions.canDelete {
            Button { actions.deleteForMe(message) } label: { Label(ShellStrings.text("Delete for me"), systemImage: "trash") }
                .accessibilityIdentifier("chat.menu.deleteForMe")
        }
        if message.canChange, actions.canDelete {
            Button(role: .destructive) { actions.deleteForEveryone(message) } label: {
                Label(ShellStrings.text("Delete for everyone"), systemImage: "trash.slash")
            }
            .accessibilityIdentifier("chat.menu.deleteForEveryone")
        }
    }

    private func copy() {
        #if os(iOS)
        UIPasteboard.general.string = message.text
        #endif
    }
}

struct EditingStrip: View {
    let message: ChatMessage
    let cancel: () -> Void

    private var old: String { message.text.isEmpty ? message.attachments.first?.name ?? "" : message.text }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "pencil").font(.callout.weight(.semibold)).foregroundStyle(ShellPalette.cream)
            VStack(alignment: .leading, spacing: 1) {
                Text(ShellStrings.text("Editing")).font(.caption.weight(.semibold)).foregroundStyle(ShellPalette.cream)
                Text(old).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button(action: cancel) {
                Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(ShellStrings.text("Cancel"))
            .accessibilityIdentifier("chat.edit.cancel")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat.editing")
    }
}

struct ChatAttachmentView: View {
    let attachment: ChatAttachment
    let person: String
    let sender: String
    let senderAway: Bool
    @ObservedObject var p2p: P2PFriends
    let open: (URL) -> Void
    @State private var stopped = false

    var body: some View {
        let local = p2p.localFile(for: attachment)
        let here = p2p.chatTransfers[attachment.id] == nil && FileManager.default.fileExists(atPath: local.path)
        Group {
            if here, attachment.isImage, let image = ChatThumbnails.image(local) {
                Button { open(local) } label: {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                        .frame(maxWidth: 240, maxHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ShellStrings.text("Open picture"))
            } else if here, attachment.isVideo {
                ChatVideoView(url: local, open: { open(local) })
            } else if here, attachment.isAudio {
                ChatAudioView(url: local)
            } else {
                ChatFileChip(attachment: attachment, file: here ? local : nil, transfer: p2p.chatTransfers[attachment.id],
                             sender: sender, senderAway: senderAway, stopped: stopped,
                             open: { open(local) }, download: download, cancel: cancel)
            }
        }
        .task(id: attachment.id) {
            guard !stopped, !FileManager.default.fileExists(atPath: p2p.localFile(for: attachment).path) else { return }
            _ = await p2p.file(for: attachment, in: person)
        }
    }

    private func download() {
        stopped = false
        p2p.download(attachment, from: person)
    }

    private func cancel() {
        stopped = true
        p2p.cancelDownload(attachment)
    }
}

struct ChatFileChip: View {
    let attachment: ChatAttachment
    let file: URL?
    let transfer: ChatTransfer?
    let sender: String
    let senderAway: Bool
    let stopped: Bool
    let open: () -> Void
    let download: () -> Void
    let cancel: () -> Void

    private var size: String { Self.bytes(attachment.size) }
    private var symbol: String {
        attachment.isImage ? "photo" : attachment.isVideo ? "film" : attachment.isAudio ? "waveform" : attachment.isPDF ? "doc.richtext" : "doc"
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).foregroundStyle(ShellPalette.cream).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(attachment.name.isEmpty ? ShellStrings.text("File") : attachment.name)
                    .lineLimit(1).truncationMode(.middle)
                status
            }
            Spacer(minLength: 4)
            trailing
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(width: 260, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture { if file != nil { open() } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(file != nil ? .isButton : [])
    }

    @ViewBuilder private var status: some View {
        if file != nil {
            Text(size).font(.caption).foregroundStyle(.secondary)
        } else if let transfer {
            switch transfer.state {
            case .running:
                ProgressView(value: transfer.fraction).tint(ShellPalette.cream)
                Text(ShellStrings.text("\(Self.bytes(transfer.done)) of \(size)")).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            case .paused:
                if transfer.done > 0 { ProgressView(value: transfer.fraction).tint(.secondary) }
                Text(transfer.done == 0
                     ? ShellStrings.text("Waiting for \(sender) to come online")
                     : ShellStrings.text("Paused, resumes when \(sender) is back"))
                    .font(.caption).foregroundStyle(.secondary)
            case .failed(let reason):
                Text(reason.isEmpty ? ShellStrings.text("Could not download") : reason)
                    .font(.caption).foregroundStyle(ShellPalette.attention).lineLimit(2)
            }
        } else if senderAway && !stopped {
            Text(ShellStrings.text("Waiting for \(sender) to come online")).font(.caption).foregroundStyle(.secondary)
        } else {
            Text(size).font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var trailing: some View {
        if file != nil {
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        } else if let transfer {
            if case .failed = transfer.state {
                Button(ShellStrings.text("Try again"), action: download).buttonStyle(.bordered).controlSize(.small)
                    .accessibilityIdentifier("chat.file.retry")
            } else {
                Button(action: cancel) { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ShellStrings.text("Cancel"))
                    .accessibilityIdentifier("chat.file.cancel")
            }
        } else if stopped {
            Button(action: download) { Image(systemName: "arrow.down.circle.fill").font(.title3).foregroundStyle(ShellPalette.cream) }
                .buttonStyle(.plain)
                .accessibilityLabel(ShellStrings.text("Download"))
                .accessibilityIdentifier("chat.file.download")
        }
    }

    static func bytes(_ count: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: count), countStyle: .file)
    }
}

struct ChatVideoView: View {
    let url: URL
    let open: () -> Void
    @State private var player: AVPlayer?
    @State private var poster: CGImage?

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
            } else {
                Button(action: start) {
                    ZStack {
                        Color.black
                        if let poster { Image(decorative: poster, scale: 1).resizable().scaledToFill() }
                        Image(systemName: "play.circle.fill").font(.system(size: 46)).symbolRenderingMode(.palette)
                            .foregroundStyle(.black, .white.opacity(0.9))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ShellStrings.text("Play video"))
            }
        }
        .frame(width: 240, height: 160)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .topTrailing) {
            Button(action: open) {
                Image(systemName: "arrow.up.left.and.arrow.down.right").font(.caption.weight(.bold)).padding(7)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .padding(6)
            .accessibilityLabel(ShellStrings.text("Open video"))
        }
        .task(id: url) { poster = await Self.poster(url) }
        .onDisappear { player?.pause() }
    }

    private func start() {
        guard player == nil else { return }
        let started = AVPlayer(url: url)
        player = started
        started.play()
    }

    static func poster(_ url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        return try? await generator.image(at: .zero).image
    }
}

@MainActor
final class ChatAudioPlayer: ObservableObject {
    @Published private(set) var playing = false
    @Published var position: Double = 0
    @Published private(set) var duration: Double = 0
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?

    func load(_ url: URL) async {
        let length = (try? await AVURLAsset(url: url).load(.duration))?.seconds ?? 0
        duration = length.isFinite ? length : 0
    }

    func toggle(_ url: URL) {
        if player == nil { prepare(url) }
        if playing {
            player?.pause()
        } else {
            player?.play()
        }
        playing.toggle()
    }

    func seek(_ seconds: Double) {
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    func stop() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        player = nil
        playing = false
    }

    private func prepare(_ url: URL) {
        let made = AVPlayer(url: url)
        player = made
        timeObserver = made.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.position = time.seconds }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: made.currentItem,
                                                             queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.playing = false
                self?.position = 0
                self?.player?.seek(to: .zero)
            }
        }
    }
}

struct ChatAudioView: View {
    let url: URL
    @StateObject private var audio = ChatAudioPlayer()

    var body: some View {
        HStack(spacing: 10) {
            Button { audio.toggle(url) } label: {
                Image(systemName: audio.playing ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 30)).symbolRenderingMode(.palette).foregroundStyle(.black, ShellPalette.cream)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(audio.playing ? ShellStrings.text("Pause playback") : ShellStrings.text("Play"))
            Slider(value: $audio.position, in: 0...max(audio.duration, 0.1), onEditingChanged: { editing in
                if !editing { audio.seek(audio.position) }
            })
            .tint(ShellPalette.cream)
            Text(Self.time(audio.playing || audio.position > 0 ? audio.position : audio.duration))
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(width: 260)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .task(id: url) { await audio.load(url) }
        .onDisappear { audio.stop() }
    }

    static func time(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

@MainActor
enum ChatThumbnails {
    private static var cache: [String: CGImage] = [:]

    static func image(_ url: URL, side: Int = 720) -> CGImage? {
        let key = "\(side):\(url.path)"
        if let hit = cache[key] { return hit }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        cache[key] = image
        return image
    }
}

struct ScreenshotPicker: View {
    let pick: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var shots: [URL] = []

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        NavigationStack {
            ScrollView {
                if shots.isEmpty {
                    Text(ShellStrings.text("No screenshots yet. Take one in a game and it shows up here."))
                        .foregroundStyle(.secondary).padding()
                } else {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(shots, id: \.self) { url in
                            Button { pick(url) } label: {
                                Color.clear.aspectRatio(16 / 9, contentMode: .fit)
                                    .overlay {
                                        if let image = ChatThumbnails.image(url, side: 360) {
                                            Image(decorative: image, scale: 1).resizable().scaledToFill()
                                        }
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(url.lastPathComponent)
                            .shellTarget("onl.chat.screenshot.\(url.lastPathComponent)", radius: 8) { pick(url) }
                        }
                    }
                    .padding()
                }
            }
            .background(ShellPalette.background)
            .onlineTitle(ShellStrings.text("Recent screenshots"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Cancel")) { dismiss() }
                        .shellTarget("onl.chat.screenshot.cancel", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
        }
        .onlineSheet("onl.chat.screenshot.cancel")
        .presentationDetents([.medium, .large])
        .task { shots = GameScreenshots.recent() }
    }
}
