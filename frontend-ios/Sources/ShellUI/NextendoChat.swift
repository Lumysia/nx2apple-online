import ImageIO
import NextendoKit
import PhotosUI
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
    @State private var photoItem: PhotosPickerItem?
    @State private var viewing: ChatPicture?
    @FocusState private var typing: Bool

    init(person: String, friends: OnlineFriends = .shared) {
        self.person = person
        self.friends = friends
        p2p = friends.p2p
    }

    private var player: OnlinePlayer? { friends.player(person: person) }
    private var name: String { player?.displayName ?? ShellStrings.text("Someone") }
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
                        NextendoChatBubble(message: message, person: person, p2p: p2p) { viewing = ChatPicture(url: $0) }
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
                        NextendoFriendDetail(friend: player, friends: friends, messages: false)
                    } label: {
                        FriendPicture(player: player, friends: friends, size: 30)
                    }
                    .accessibilityLabel(ShellStrings.text("About \(name)"))
                    .accessibilityIdentifier("chat.friend")
                }
            }
        }
        .task { await p2p.openChat(with: person) }
        .onDisappear { p2p.closeChat(with: person) }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            sendPicture(item)
        }
        #if os(iOS)
        .fullScreenCover(item: $viewing) { ChatPictureViewer(picture: $0) }
        #else
        .sheet(item: $viewing) { ChatPictureViewer(picture: $0) }
        #endif
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let message = problem ?? p2p.chatError {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(ShellPalette.attention)
                    .padding(.horizontal, 6)
            }
            HStack(spacing: 10) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Image(systemName: sending ? "hourglass" : "photo.on.rectangle")
                        .font(.system(size: 17, weight: .medium))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .disabled(sending)
                .accessibilityLabel(ShellStrings.text("Send a picture"))
                .accessibilityIdentifier("chat.picture")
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

    private func sendPicture(_ item: PhotosPickerItem) {
        guard !sending else { return }
        let caption = draft
        sending = true
        problem = nil
        Task {
            defer { sending = false }
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                problem = ShellStrings.text("This picture could not be read.")
                return
            }
            guard UInt64(data.count) <= P2PFriends.chatPictureLimit else {
                let limit = ByteCountFormatter.string(fromByteCount: Int64(P2PFriends.chatPictureLimit), countStyle: .file)
                problem = ShellStrings.text("This picture is too big to send. Pictures up to \(limit) go through.")
                return
            }
            let type = item.supportedContentTypes.first { $0.conforms(to: .image) }
            let ext = type?.preferredFilenameExtension ?? "jpg"
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chat-out", isDirectory: true)
            let file = folder.appendingPathComponent("picture-\(Int(Date().timeIntervalSince1970)).\(ext)")
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try data.write(to: file, options: .atomic)
            } catch {
                problem = ShellStrings.text("This picture could not be read.")
                return
            }
            if await p2p.send(picture: file, caption: caption, to: person), draft == caption { draft = "" }
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func day(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return ShellStrings.text("Today") }
        if Calendar.current.isDateInYesterday(date) { return ShellStrings.text("Yesterday") }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

struct ChatPicture: Identifiable {
    let url: URL
    var id: URL { url }
}

struct NextendoChatBubble: View {
    let message: ChatMessage
    let person: String
    let p2p: P2PFriends
    let open: (URL) -> Void

    var body: some View {
        HStack(spacing: 0) {
            if message.mine { Spacer(minLength: 56) }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: 3) {
                ForEach(message.attachments) { attachment in
                    ChatAttachmentView(attachment: attachment, person: person, p2p: p2p, open: open)
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .foregroundStyle(message.mine ? Color.black : Color.primary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(message.mine ? ShellPalette.cream : Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 18))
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
    let p2p: P2PFriends
    let open: (URL) -> Void
    @State private var url: URL?
    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        Button { if let url { open(url) } } label: { content }
            .buttonStyle(.plain)
            .disabled(url == nil)
            .accessibilityLabel(attachment.isImage ? ShellStrings.text("Open picture") : attachment.name)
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
            Image(decorative: image, scale: 1).resizable().scaledToFit()
                .frame(maxWidth: 240, maxHeight: 240)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        } else if attachment.isImage, !failed {
            ProgressView()
                .frame(width: 180, height: 110)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        } else {
            Label(failed ? ShellStrings.text("Picture not available right now") : attachment.name, systemImage: attachment.isImage ? "photo" : "doc")
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

struct ChatPictureViewer: View {
    let picture: ChatPicture
    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @GestureState private var pinch: CGFloat = 1

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image = ChatThumbnails.image(picture.url, side: 2400) {
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                        .scaleEffect(max(1, zoom * pinch))
                        .gesture(MagnifyGesture()
                            .updating($pinch) { value, state, _ in state = value.magnification }
                            .onEnded { value in withAnimation(.smooth) { zoom = min(4, max(1, zoom * value.magnification)) } })
                        .onTapGesture(count: 2) { withAnimation(.smooth) { zoom = zoom > 1 ? 1 : 2 } }
                        .accessibilityLabel(ShellStrings.text("Open picture"))
                } else {
                    Label(ShellStrings.text("Picture not available right now"), systemImage: "photo").foregroundStyle(.secondary)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }.accessibilityIdentifier("chat.viewer.done")
                }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: picture.url).accessibilityIdentifier("chat.viewer.share")
                }
            }
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
        }
        .preferredColorScheme(.dark)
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

struct ChatsSection: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends

    init(friends: OnlineFriends) {
        self.friends = friends
        p2p = friends.p2p
    }

    var body: some View {
        if !p2p.chatList.isEmpty {
            Section(ShellStrings.text("Chats")) {
                ForEach(p2p.chatList) { chat in
                    let player = friends.player(person: chat.person)
                    let name = player?.displayName ?? ShellStrings.text("Someone")
                    NavigationLink {
                        NextendoChatView(person: chat.person, friends: friends)
                    } label: {
                        HStack(spacing: 12) {
                            FriendPicture(player: player, friends: friends, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(name).font(chat.unread > 0 ? .body.weight(.semibold) : .body).lineLimit(1)
                                    if chat.muted { Image(systemName: "bell.slash.fill").font(.caption2).foregroundStyle(.secondary) }
                                }
                                Text(Self.preview(chat)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 4) {
                                if let last = chat.last {
                                    Text(Self.when(last.sent)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                                }
                                ChatCountBadge(count: chat.unread)
                            }
                        }
                    }
                    .accessibilityLabel(name)
                    .accessibilityValue(chat.unread > 0 ? ShellStrings.text("\(String(chat.unread)) unread") : Self.preview(chat))
                    .accessibilityIdentifier("friends.chat.\(chat.person)")
                }
            }
        }
    }

    static func preview(_ chat: ChatConversation) -> String {
        guard let last = chat.last else { return "" }
        let line = last.text.isEmpty
            ? (last.attachments.isEmpty ? "" : ShellStrings.text("Photo"))
            : last.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return last.mine ? ShellStrings.text("You: \(line)") : line
    }

    static func when(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(date: .abbreviated, time: .omitted)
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
