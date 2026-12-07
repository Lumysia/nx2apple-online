import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers
import NXCore
import NXLauncher
import NXModel
import NextendoKit

struct ChatTarget: Identifiable, Equatable {
    let person: String
    var id: String { person }
}

extension OnlineFriends {
    func player(person: String) -> OnlinePlayer? {
        (list.friends + list.requests + list.sent + blocked).first { $0.key.p2p == person }
    }
}

struct ChatSheet: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    private let person: String
    private let close: () -> Void
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus
    @Environment(\.dsSheetMaxHeight) private var maxHeight
    @State private var draft = ""
    @State private var sending = false
    @State private var picking = false
    @State private var dropping = false
    @State private var problem: String?
    @State private var loadingEarlier = false
    @FocusState private var typing: Bool

    static let scope = "chat"
    static let pictureTypes: [UTType] = [.png, .jpeg, .heic, .gif, .webP]

    init(friends: OnlineFriends, person: String, close: @escaping () -> Void) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        self.person = person
        self.close = close
    }

    private var player: OnlinePlayer? { friends.player(person: person) }
    private var name: String { player?.displayName ?? loc.t("friends.chat.someone") }
    private var messages: [ChatMessage] { p2p.messages(with: person) }
    private var canSend: Bool { !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

    var body: some View {
        VStack(spacing: 0) {
            header
            CardDivider()
            conversation
            if let message = problem ?? p2p.chatError {
                DSRowMessageView(.warning(message))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DS.Space.l).padding(.top, DS.Space.s)
            }
            composer
        }
        .frame(width: 560, height: min(640, maxHeight))
        .dsSheetSurface()
        .overlay { if dropping { dropHint } }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropping, perform: drop)
        .padScope(Self.scope, pad)
        .onAppear {
            pad.scope = Self.scope
            typing = true
        }
        .task { await p2p.openChat(with: person) }
        .onDisappear { p2p.closeChat(with: person) }
        .onExitCommand(perform: close)
    }

    private var header: some View {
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
            Spacer(minLength: DS.Space.s)
            Button(loc.t("friends.chat.close"), action: close)
                .buttonStyle(DSSecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padTarget("chat.cancel", scope: Self.scope, activate: close)
        }
        .padding(.horizontal, DS.Space.l).padding(.vertical, DS.Space.m)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Space.xs) {
                    if p2p.hasEarlier(with: person) {
                        Button(loc.t("friends.chat.loadEarlier"), action: loadEarlier)
                            .buttonStyle(DSSecondaryButtonStyle())
                            .disabled(loadingEarlier)
                            .padTarget("chat.earlier", scope: Self.scope, enabled: !loadingEarlier, activate: loadEarlier)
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
                        ChatBubble(message: message, person: person, p2p: p2p, locale: locale).id(message.id)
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
            Button { picking.toggle() } label: {
                Image(systemName: "photo.on.rectangle").font(.system(size: 16, weight: .medium))
            }
            .buttonStyle(LauncherIconButtonStyle())
            .disabled(sending)
            .help(loc.t("friends.chat.picture")).accessibilityLabel(loc.t("friends.chat.picture"))
            .padTarget("chat.picture", scope: Self.scope, enabled: !sending) { picking.toggle() }
            .popover(isPresented: $picking, arrowEdge: .top) {
                ScreenshotPicker(pick: { url in picking = false; sendPicture(url) },
                                 choose: { picking = false; DispatchQueue.main.async { chooseFile() } },
                                 close: { picking = false })
                    .environmentObject(loc)
                    .environmentObject(pad)
            }
            TextField(loc.t("friends.chat.placeholder"), text: $draft)
                .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                .padding(.horizontal, DS.Space.s).frame(height: LauncherControl.height)
                .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
                .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(typing ? DS.Color.accent : DS.Color.separator))
                .focused($typing)
                .onSubmit(send)
                .accessibilityLabel(loc.t("friends.chat.placeholder"))
                .padTarget("chat.field", scope: Self.scope, radius: DS.Radius.chip) { typing = true }
            Button(action: send) {
                Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(DS.Color.accentOn)
                    .frame(width: 30, height: 30).background(DS.Color.accent, in: Circle())
            }
            .buttonStyle(.plain).launcherHover(enabled: canSend)
            .disabled(!canSend).opacity(canSend ? 1 : 0.4)
            .help(loc.t("friends.chat.send")).accessibilityLabel(loc.t("friends.chat.send"))
            .padTarget("chat.send", scope: Self.scope, enabled: canSend, activate: send)
        }
        .padding(DS.Space.l)
    }

    private var dropHint: some View {
        ZStack {
            DS.Color.background.opacity(0.85)
            RoundedRectangle(cornerRadius: DS.Radius.sheet).strokeBorder(DS.Color.accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .padding(DS.Space.m)
            Label(loc.t("friends.chat.drop"), systemImage: "photo").font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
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

    private func sendPicture(_ url: URL) {
        guard !sending else { return }
        guard Self.isPicture(url) else { problem = loc.t("friends.chat.notPicture"); return }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
        guard size <= P2PFriends.chatPictureLimit else {
            problem = String(format: loc.t("friends.chat.tooBig"),
                             ByteCountFormatter.string(fromByteCount: Int64(P2PFriends.chatPictureLimit), countStyle: .file))
            return
        }
        let caption = draft
        sending = true
        problem = nil
        Task {
            if await p2p.send(picture: url, caption: caption, to: person), draft == caption { draft = "" }
            sending = false
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.pictureTypes
        panel.allowsMultipleSelection = false
        panel.directoryURL = GameScreenshots.folder
        guard panel.runModal() == .OK, let url = panel.url else { return }
        sendPicture(url)
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
            guard let url else { return }
            DispatchQueue.main.async { sendPicture(url) }
        }
        return true
    }

    static func isPicture(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return pictureTypes.contains { type.conforms(to: $0) }
    }
}

struct ChatBubble: View {
    let message: ChatMessage
    let person: String
    let p2p: P2PFriends
    let locale: Locale
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        HStack(spacing: 0) {
            if message.mine { Spacer(minLength: 72) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: DS.Space.xxs) {
                ForEach(message.attachments) { attachment in
                    ChatAttachmentView(attachment: attachment, person: person, p2p: p2p)
                }
                if !message.text.isEmpty {
                    Text(message.text).font(DS.Font.body)
                        .foregroundStyle(message.mine ? DS.Color.accentOn : DS.Color.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
                        .background(message.mine ? DS.Color.accent : DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 14))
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

struct ChatAttachmentView: View {
    let attachment: ChatAttachment
    let person: String
    let p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var url: URL?
    @State private var image: NSImage?
    @State private var failed = false

    var body: some View {
        Button(action: open) { content }
            .buttonStyle(.plain)
            .launcherHover(enabled: url != nil)
            .disabled(url == nil)
            .help(attachment.isImage ? loc.t("friends.chat.openPicture") : attachment.name)
            .accessibilityLabel(attachment.isImage ? loc.t("friends.chat.openPicture") : attachment.name)
            .padTarget("chat.attachment." + attachment.id, scope: ChatSheet.scope, radius: 12, enabled: url != nil, activate: open)
            .task(id: attachment.id) {
                guard url == nil else { return }
                let file = await p2p.file(for: attachment, in: person)
                url = file
                if attachment.isImage { image = file.flatMap { ChatThumbnails.image($0) } }
                failed = file == nil || (attachment.isImage && image == nil)
            }
    }

    @ViewBuilder private var content: some View {
        if attachment.isImage, let image {
            Image(nsImage: image).resizable().scaledToFit()
                .frame(maxWidth: 260, maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.Color.separator))
        } else if attachment.isImage, !failed {
            ProgressView().controlSize(.small)
                .frame(width: 180, height: 110)
                .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: 12))
        } else {
            Label(failed ? loc.t("friends.chat.unavailable") : attachment.name, systemImage: attachment.isImage ? "photo" : "doc")
                .font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
                .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
                .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func open() {
        if let url { NSWorkspace.shared.open(url) }
    }
}

struct ScreenshotPicker: View {
    let pick: (URL) -> Void
    let choose: () -> Void
    let close: () -> Void
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus
    @State private var shots: [URL] = []

    static let scope = "chat.shots"
    private let columns = Array(repeating: GridItem(.fixed(120), spacing: DS.Space.s), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack {
                Text(loc.t("friends.chat.screenshots")).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
                Spacer(minLength: DS.Space.s)
                Button(action: choose) { Label(loc.t("friends.chat.chooseFile"), systemImage: "folder") }
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget("chat.chooseFile", scope: Self.scope, activate: choose)
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)) }
                    .buttonStyle(LauncherIconButtonStyle(size: 28))
                    .keyboardShortcut(.cancelAction)
                    .help(loc.t("friends.chat.close")).accessibilityLabel(loc.t("friends.chat.close"))
                    .padTarget(Self.scope + ".cancel", scope: Self.scope, activate: close)
            }
            if shots.isEmpty {
                Text(loc.t("friends.chat.noScreenshots")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: DS.Space.s) {
                        ForEach(shots, id: \.self) { url in
                            Button { pick(url) } label: {
                                ScreenshotThumbnail(url: url)
                            }
                            .buttonStyle(.plain).launcherHover()
                            .help(url.deletingLastPathComponent().lastPathComponent + " · " + url.lastPathComponent)
                            .accessibilityLabel(url.lastPathComponent)
                            .padTarget("chat.shot." + url.path, scope: Self.scope, radius: 8) { pick(url) }
                        }
                    }
                }
                .frame(height: min(CGFloat((shots.count + 2) / 3) * (68 + DS.Space.s), 300))
            }
        }
        .padding(DS.Space.m)
        .frame(width: 3 * 120 + 2 * DS.Space.s + 2 * DS.Space.m)
        .padScope(Self.scope, pad)
        .onAppear {
            shots = GameScreenshots.recent()
            pad.scope = Self.scope
        }
        .onDisappear { if pad.scope == Self.scope { pad.scope = ChatSheet.scope } }
    }
}

struct ScreenshotThumbnail: View {
    let url: URL
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            DS.Color.surface
            if let image { Image(nsImage: image).resizable().scaledToFill() }
        }
        .frame(width: 120, height: 68)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DS.Color.separator))
        .task(id: url) { image = ChatThumbnails.image(url, side: 240) }
    }
}

@MainActor
enum ChatThumbnails {
    private static var cache: [String: NSImage] = [:]

    static func image(_ url: URL, side: Int = 520) -> NSImage? {
        let key = "\(side):\(url.path)"
        if let hit = cache[key] { return hit }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: side,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
        cache[key] = image
        return image
    }
}
