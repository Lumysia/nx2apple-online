import SwiftUI
import AppKit
import AVFoundation
import AVKit
import ImageIO
import Quartz
import NXCore
import NXLauncher
import NXModel
import BurrowModel
import OnlineKit

struct ChatAttachmentView: View {
    let attachment: ChatAttachment
    let person: String
    let sender: String?
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var local: URL?
    @State private var asked = false

    static let fetchesBy: UInt64 = 50 * 1024 * 1024

    private var transfer: ChatTransfer? { p2p.chatTransfers[attachment.id] }
    private var fetchesByItself: Bool { attachment.isImage || attachment.size <= Self.fetchesBy }

    var body: some View {
        Group {
            if let local, attachment.isImage {
                ChatPicture(url: local)
            } else if let local, attachment.isVideo {
                ChatVideo(url: local)
            } else if let local, attachment.isAudio {
                ChatAudio(url: local, name: attachment.name)
            } else {
                ChatFileChip(attachment: attachment, local: local, transfer: transfer, sender: sender, fetch: fetch,
                             cancel: { p2p.cancelDownload(attachment) })
            }
        }
        .task(id: attachment.id) { refresh(start: fetchesByItself) }
        .onChange(of: transfer == nil) { _ in refresh(start: false) }
    }

    private func refresh(start: Bool) {
        let url = p2p.localFile(for: attachment)
        if FileManager.default.fileExists(atPath: url.path) {
            local = url
        } else if start || asked {
            Task { local = await p2p.file(for: attachment, in: person) }
        }
    }

    private func fetch() {
        asked = true
        p2p.download(attachment, from: person)
    }
}

struct ChatPicture: View {
    let url: URL
    @EnvironmentObject private var loc: Localizer
    @State private var image: NSImage?

    var body: some View {
        Button { QuickLook.shared.show(url) } label: {
            Group {
                if let image {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 280, maxHeight: 280)
                } else {
                    ProgressView().controlSize(.small).frame(width: 180, height: 110)
                }
            }
            .background(DS.Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.Color.separator))
        }
        .buttonStyle(.plain).launcherHover()
        .help(loc.t("friends.chat.openPicture")).accessibilityLabel(loc.t("friends.chat.openPicture"))
        .contextMenu { ChatFileActions(url: url) }
        .padTarget("chat.file." + url.lastPathComponent, scope: "main", radius: 12) { QuickLook.shared.show(url) }
        .task(id: url) { image = ChatThumbnails.image(url) }
    }
}

struct ChatVideo: View {
    let url: URL
    @EnvironmentObject private var loc: Localizer
    @State private var poster: NSImage?
    @State private var playing = false

    var body: some View {
        Group {
            if playing {
                InlinePlayer(url: url).frame(width: 320, height: 180)
            } else {
                Button { playing = true } label: {
                    ZStack {
                        DS.Color.surface
                        if let poster { Image(nsImage: poster).resizable().scaledToFill() }
                        Image(systemName: "play.circle.fill").font(.system(size: 44)).symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .black.opacity(0.45))
                    }
                    .frame(width: 320, height: 180)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).launcherHover()
                .accessibilityLabel(loc.t("friends.chat.playVideo"))
                .padTarget("chat.file." + url.lastPathComponent, scope: "main", radius: 12) { playing = true }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.Color.separator))
        .contextMenu { ChatFileActions(url: url) }
        .task(id: url) { poster = await ChatThumbnails.poster(url) }
    }
}

struct InlinePlayer: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.player = AVPlayer(url: url)
        view.player?.play()
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {}

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
        view.player = nil
    }
}

@MainActor
final class AudioPlayback: ObservableObject {
    @Published var playing = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    private var player: AVPlayer?
    private var observer: Any?
    private var ended: NSObjectProtocol?

    func load(_ url: URL) async {
        let asset = AVURLAsset(url: url)
        if let length = try? await asset.load(.duration), length.isNumeric { duration = length.seconds }
        let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        self.player = player
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.position = time.seconds }
        }
        ended = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.playing = false
                self?.seek(0)
            }
        }
    }

    func toggle() {
        guard let player else { return }
        if playing { player.pause() } else { player.play() }
        playing.toggle()
    }

    func seek(_ seconds: Double) {
        position = seconds
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    func stop() {
        player?.pause()
        if let observer { player?.removeTimeObserver(observer) }
        if let ended { NotificationCenter.default.removeObserver(ended) }
        observer = nil
        ended = nil
        player = nil
        playing = false
    }

    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return total >= 3600 ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60) : String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct ChatAudio: View {
    let url: URL
    let name: String
    @EnvironmentObject private var loc: Localizer
    @StateObject private var playback = AudioPlayback()

    var body: some View {
        HStack(spacing: DS.Space.s) {
            Button { playback.toggle() } label: {
                Image(systemName: playback.playing ? "pause.fill" : "play.fill").font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DS.Color.accentOn).frame(width: 30, height: 30).background(DS.Color.accent, in: Circle())
            }
            .buttonStyle(.plain).launcherHover()
            .accessibilityLabel(loc.t(playback.playing ? "friends.chat.pause" : "friends.chat.play"))
            .padTarget("chat.file." + url.lastPathComponent, scope: "main", activate: { playback.toggle() },
                       adjust: { step in playback.seek(min(max(playback.position + Double(step) * 5, 0), playback.duration)) })
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(DS.Font.callout).foregroundStyle(DS.Color.textPrimary).lineLimit(1).truncationMode(.middle)
                Slider(value: Binding(get: { playback.position }, set: { playback.seek($0) }), in: 0...max(playback.duration, 0.1))
                    .controlSize(.mini)
                    .accessibilityLabel(name)
                Text("\(AudioPlayback.clock(playback.position)) / \(AudioPlayback.clock(playback.duration))")
                    .font(DS.Font.footnote).monospacedDigit().foregroundStyle(DS.Color.textTertiary)
            }
        }
        .padding(DS.Space.s)
        .frame(width: 280)
        .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: 12))
        .contextMenu { ChatFileActions(url: url) }
        .task(id: url) { await playback.load(url) }
        .onDisappear { playback.stop() }
    }
}

struct ChatFileChip: View {
    let attachment: ChatAttachment
    let local: URL?
    let transfer: ChatTransfer?
    let sender: String?
    let fetch: () -> Void
    let cancel: () -> Void
    @EnvironmentObject private var loc: Localizer

    private var id: String { "chat.file." + attachment.id }

    var body: some View {
        HStack(spacing: DS.Space.s) {
            Button(action: open) {
                HStack(spacing: DS.Space.s) {
                    icon.frame(width: 32, height: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(attachment.name.isEmpty ? loc.t(ChatFormat.kindKey(attachment)) : attachment.name)
                            .font(DS.Font.callout).foregroundStyle(DS.Color.textPrimary).lineLimit(1).truncationMode(.middle)
                        if let transfer, local == nil, case .running = transfer.state {
                            ProgressView(value: transfer.fraction).progressViewStyle(.linear).controlSize(.small)
                        }
                        Text(status).font(DS.Font.footnote).monospacedDigit()
                            .foregroundStyle(failed ? DS.Color.statusWarning : DS.Color.textTertiary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).launcherHover(enabled: local != nil)
            .disabled(local == nil)
            .help(local == nil ? status : loc.t("friends.chat.quickLook"))
            .accessibilityLabel(attachment.name)
            .accessibilityValue(status)
            .padTarget(id, scope: "main", radius: 12, enabled: local != nil, activate: open)
            if let local {
                Button { NSWorkspace.shared.activateFileViewerSelecting([local]) } label: { Image(systemName: "folder") }
                    .buttonStyle(LauncherIconButtonStyle(size: 28))
                    .help(loc.t("friends.chat.showInFinder")).accessibilityLabel(loc.t("friends.chat.showInFinder"))
                    .padTarget(id + ".finder", scope: "main") { NSWorkspace.shared.activateFileViewerSelecting([local]) }
                ShareLink(item: local) { Image(systemName: "square.and.arrow.up") }
                    .buttonStyle(LauncherIconButtonStyle(size: 28))
                    .help(loc.t("friends.chat.share")).accessibilityLabel(loc.t("friends.chat.share"))
            } else if transfer == nil || failed {
                Button(loc.t(failed ? "friends.chat.retry" : "friends.chat.download"), action: fetch)
                    .buttonStyle(LauncherSecondaryButtonStyle())
                    .padTarget(id + ".fetch", scope: "main", activate: fetch)
            } else {
                Button(action: cancel) { Image(systemName: "xmark") }
                    .buttonStyle(LauncherIconButtonStyle(size: 28))
                    .help(loc.t("friends.chat.cancelDownload")).accessibilityLabel(loc.t("friends.chat.cancelDownload"))
                    .padTarget(id + ".cancel", scope: "main", activate: cancel)
            }
        }
        .padding(.horizontal, DS.Space.s).padding(.vertical, DS.Space.xs)
        .frame(maxWidth: 340, alignment: .leading)
        .background(DS.Color.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(DS.Color.separator))
        .contextMenu { if let local { ChatFileActions(url: local) } }
    }

    private var failed: Bool {
        if case .failed = transfer?.state { return true }
        return false
    }

    @ViewBuilder private var icon: some View {
        if let local {
            Image(nsImage: NSWorkspace.shared.icon(forFile: local.path)).resizable().scaledToFit()
        } else {
            Image(systemName: attachment.isPDF ? "doc.richtext" : attachment.isVideo ? "film" : attachment.isAudio ? "waveform" : attachment.isImage ? "photo" : "doc")
                .font(.system(size: 22, weight: .regular)).foregroundStyle(DS.Color.textSecondary)
        }
    }

    private var status: String {
        let size = ChatFormat.size(attachment.size)
        guard local == nil, let transfer else { return size }
        let who = sender ?? loc.t("friends.chat.someone")
        switch transfer.state {
        case .running:
            if transfer.done == 0 { return String(format: loc.t("friends.chat.starting"), size) }
            return String(format: loc.t("friends.chat.progress"), ChatFormat.size(transfer.done), size)
        case .paused:
            if transfer.done == 0 { return String(format: loc.t("friends.chat.waitingFor"), who) }
            return String(format: loc.t("friends.chat.paused"), who)
        case .failed(let reason):
            return reason.isEmpty ? loc.t("friends.chat.unavailable") : reason
        }
    }

    private func open() {
        if let local { QuickLook.shared.show(local) }
    }
}

struct ChatFileActions: View {
    let url: URL
    @EnvironmentObject private var loc: Localizer

    var body: some View {
        Button(loc.t("friends.chat.quickLook")) { QuickLook.shared.show(url) }
        Button(loc.t("friends.chat.open")) { NSWorkspace.shared.open(url) }
        Button(loc.t("friends.chat.showInFinder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        ShareLink(loc.t("friends.chat.share"), item: url)
    }
}

@MainActor
final class QuickLook: NSObject, QLPreviewPanelDataSource {
    static let shared = QuickLook()
    private var url: URL?

    func show(_ url: URL) {
        self.url = url
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { url == nil ? 0 : 1 }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        MainActor.assumeIsolated { url as NSURL? }
    }
}

@MainActor
enum ChatThumbnails {
    private static var cache: [String: NSImage] = [:]

    static func image(_ url: URL, side: Int = 560) -> NSImage? {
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

    static func poster(_ url: URL) async -> NSImage? {
        let key = "poster:\(url.path)"
        if let hit = cache[key] { return hit }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 360)
        guard let frame = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)) else { return nil }
        let cgImage = frame.image
        let image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width / 2, height: cgImage.height / 2))
        cache[key] = image
        return image
    }
}

struct ScreenshotPicker: View {
    let pick: (URL) -> Void
    let close: () -> Void
    @EnvironmentObject private var loc: Localizer
    @State private var shots: [URL] = []

    private let columns = Array(repeating: GridItem(.fixed(120), spacing: DS.Space.s), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack {
                Text(loc.t("friends.chat.screenshots")).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
                Spacer(minLength: DS.Space.s)
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)) }
                    .buttonStyle(LauncherIconButtonStyle(size: 28))
                    .keyboardShortcut(.cancelAction)
                    .help(loc.t("friends.chat.close")).accessibilityLabel(loc.t("friends.chat.close"))
            }
            if shots.isEmpty {
                Text(loc.t("friends.chat.noScreenshots")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: DS.Space.s) {
                        ForEach(shots, id: \.self) { url in
                            Button { pick(url) } label: { ScreenshotThumbnail(url: url) }
                                .buttonStyle(.plain).launcherHover()
                                .help(url.deletingLastPathComponent().lastPathComponent + " · " + url.lastPathComponent)
                                .accessibilityLabel(url.lastPathComponent)
                        }
                    }
                }
                .frame(height: min(CGFloat((shots.count + 2) / 3) * (68 + DS.Space.s), 300))
            }
        }
        .padding(DS.Space.m)
        .frame(width: 3 * 120 + 2 * DS.Space.s + 2 * DS.Space.m)
        .onAppear { shots = GameScreenshots.recent() }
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
