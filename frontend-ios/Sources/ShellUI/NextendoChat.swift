import AVFoundation
import AVKit
import CoreTransferable
import ImageIO
import NextendoKit
import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

extension OnlineFriends {
    func player(person: String) -> OnlinePlayer? {
        (list.friends + list.requests + list.sent + blocked).first { $0.key.p2p == person }
    }
}

struct NextendoChatView: View {
    let person: String
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @State private var draft = ""
    @State private var sending = false
    @State private var problem: String?
    @State private var loadingEarlier = false
    @State private var choosingPhotos = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var preview: URL?
    @FocusState private var typing: Bool

    init(person: String, friends: OnlineFriends = .shared) {
        self.person = person
        self.friends = friends
        p2p = friends.p2p
    }

    private var player: OnlinePlayer? { friends.player(person: person) }
    private var name: String { player?.displayName ?? ShellStrings.text("Someone") }
    private var away: Bool { player?.presence.status == .offline }
    private var messages: [ChatMessage] { p2p.messages(with: person) }
    private var canSend: Bool { !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if p2p.hasEarlier(with: person) {
                        Button(ShellStrings.text("Load earlier messages"), action: loadEarlier)
                            .buttonStyle(.bordered)
                            .disabled(loadingEarlier)
                            .padding(.bottom, 8)
                            .accessibilityIdentifier("chat.earlier")
                    }
                    if messages.isEmpty {
                        Text(ShellStrings.text("No messages yet. Say hello to \(name)."))
                            .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity).padding(.top, 40)
                    }
                    ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                        if index == 0 || !Calendar.current.isDate(messages[index - 1].sent, inSameDayAs: message.sent) {
                            Text(Self.day(message.sent)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        NextendoChatBubble(message: message, person: person, sender: name, senderAway: away, p2p: p2p) { preview = $0 }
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
        .navigationTitle(name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let player {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        FriendProfileView(friend: player, friends: friends, messages: false)
                    } label: {
                        FriendPicture(player: player, friends: friends, size: 30, status: player.presence.status)
                    }
                    .accessibilityLabel(ShellStrings.text("About \(name)"))
                    .accessibilityIdentifier("chat.friend")
                }
            }
        }
        .task { await p2p.openChat(with: person) }
        .onDisappear { p2p.closeChat(with: person) }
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
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let message = problem ?? p2p.chatError {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(ShellPalette.attention)
                    .padding(.horizontal, 6)
            }
            HStack(spacing: 10) {
                Menu {
                    Button { choosingPhotos = true } label: { Label(ShellStrings.text("Photos and videos"), systemImage: "photo.on.rectangle") }
                        .accessibilityIdentifier("chat.attach.photos")
                    Button { importing = true } label: { Label(ShellStrings.text("From Files"), systemImage: "folder") }
                        .accessibilityIdentifier("chat.attach.files")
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
                HStack(spacing: 6) {
                    TextField(ShellStrings.text("Write a message"), text: $draft)
                        .focused($typing)
                        .submitLabel(.send)
                        .onSubmit(send)
                        .accessibilityIdentifier("chat.field")
                    Button(action: send) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 28))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.black, ShellPalette.cream)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .opacity(canSend ? 1 : 0.4)
                    .accessibilityLabel(ShellStrings.text("Send"))
                    .accessibilityIdentifier("chat.send")
                }
                .padding(.leading, 14).padding(.trailing, 5).padding(.vertical, 5)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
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
            guard await p2p.send(files: chunk, caption: first ? caption : "", to: person) else { return }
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

struct NextendoChatBubble: View {
    let message: ChatMessage
    let person: String
    let sender: String
    let senderAway: Bool
    @ObservedObject var p2p: P2PFriends
    let open: (URL) -> Void

    private var roomLink: String? {
        message.text.split(whereSeparator: \.isWhitespace).map(String.init).first { $0.hasPrefix("nx2a-online://room/") }
    }

    var body: some View {
        HStack(spacing: 0) {
            if message.mine { Spacer(minLength: 56) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: 3) {
                ForEach(message.attachments) { attachment in
                    ChatAttachmentView(attachment: attachment, person: person, sender: sender, senderAway: senderAway && !message.mine,
                                       p2p: p2p, open: open)
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .foregroundStyle(message.mine ? Color.black : Color.primary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(message.mine ? ShellPalette.cream : Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
                }
                if let link = roomLink, !message.mine, p2p.room?.link != link {
                    Button { Task { await OnlineLinks.join(link, friends: p2p) } } label: {
                        Label(ShellStrings.text("Join"), systemImage: "shareplay")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("chat.join")
                }
                HStack(spacing: 4) {
                    Text(message.sent.formatted(date: .omitted, time: .shortened))
                    if message.mine {
                        Image(systemName: message.delivered ? "checkmark" : "clock")
                            .font(.system(size: 9, weight: .semibold))
                            .accessibilityLabel(message.delivered ? ShellStrings.text("Delivered") : ShellStrings.text("Not delivered yet"))
                    }
                }
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            }
            if !message.mine { Spacer(minLength: 56) }
        }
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

struct ChatCountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 9 ? "9+" : String(count))
                .font(.caption2.bold()).monospacedDigit().foregroundStyle(.white)
                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                .background(Color.red, in: Capsule())
                .accessibilityHidden(true)
        }
    }
}
