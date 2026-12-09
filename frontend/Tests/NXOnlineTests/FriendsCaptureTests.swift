import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
import BurrowModel
import OnlineKit

@MainActor final class FriendsCaptureTests: XCTestCase {
    static let pageSize = CGSize(width: 1000, height: 2200)
    static let cardSize = CGSize(width: 760, height: 420)
    static let panelSize = CGSize(width: 420, height: 400)

    func testTheFriendsViewsDrawInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        for lang in Lang.all {
            let loc = Localizer(lang)
            let friends = OnlineFriends.sample()
            let sheet = try XCTUnwrap(Self.png(MyProfilePage(friends: friends, presence: OnlinePresenceFeed(p2p: friends.p2p))
                                                   .background(DS.Color.background).launcherAppearance(),
                                               loc: loc, size: Self.pageSize), lang.code)
            XCTAssertGreaterThan(sheet.count, 10_000, "My profile draws in \(lang.code)")
            for size in ChatCaptureTests.windowSizes {
                let window = try XCTUnwrap(Self.png(MyProfilePage(friends: friends, presence: OnlinePresenceFeed(p2p: friends.p2p))
                                                        .background(DS.Color.background).launcherAppearance(),
                                                    loc: loc, size: size), lang.code)
                if let folder { try window.write(to: folder.appendingPathComponent("profile-\(Int(size.width))-\(lang.code).png")) }
            }
            let card = try XCTUnwrap(Self.png(CardPage { OnlineSettingsPage(friends: friends) }, loc: loc, size: Self.cardSize), lang.code)
            XCTAssertGreaterThan(card.count, 5_000, "the online card draws in \(lang.code)")
            let checked = try XCTUnwrap(Self.png(CardPage { OnlineSettingsPage(friends: friends, report: Self.networkReport) },
                                                 loc: loc, size: CGSize(width: 760, height: 620)), lang.code)
            XCTAssertGreaterThan(checked.count, 5_000, "the network check draws in \(lang.code)")
            if let folder { try checked.write(to: folder.appendingPathComponent("online-network-check-\(lang.code).png")) }
            let newcomer = OnlineFriends(p2p: .sampleSetup())
            let setup = try XCTUnwrap(Self.png(FriendsPage(friends: newcomer, navigation: OnlineNavigation()), loc: loc, size: ChatCaptureTests.windowSizes[0]), lang.code)
            XCTAssertGreaterThan(setup.count, 10_000, "the Friends tab before a player draws in \(lang.code)")
            if let folder {
                try setup.write(to: folder.appendingPathComponent("friends-setup-\(lang.code).png"))
                try sheet.write(to: folder.appendingPathComponent("profile-full-\(lang.code).png"))
                try card.write(to: folder.appendingPathComponent("online-pointer-\(lang.code).png"))
            }
            for (state, hosting) in [("start", nil), ("hosting", true), ("joined", false)] as [(String, Bool?)] {
                let panel = PlayTogetherPanel(titleID: "0400C3F00006E000", name: "Mario Kart World", p2p: .sample(hosting: hosting), play: {}, browse: {})
                let png = try XCTUnwrap(Self.png(CardPage { panel.background(DS.Color.surface).clipShape(RoundedRectangle(cornerRadius: 12)) },
                                                 loc: loc, size: Self.panelSize), lang.code)
                XCTAssertGreaterThan(png.count, 5_000, "Play together (\(state)) draws in \(lang.code)")
                if let folder { try png.write(to: folder.appendingPathComponent("together-\(state)-\(lang.code).png")) }
            }
        }
    }

    func testThePlayerSetupAndDevicesDraw() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        for lang in Lang.all {
            let loc = Localizer(lang)
            let devices = P2PFriends.sampleDevices()
            let scenes: [(String, AnyView)] = [
                ("setup", AnyView(PlayerSetupCard(p2p: .sampleSetup()))),
                ("link-code", AnyView(PlayerSetupCard(p2p: .sampleLinking(words: false)))),
                ("link-words", AnyView(PlayerSetupCard(p2p: .sampleLinking(words: true)))),
                ("recovery-phrase", AnyView(RecoveryPhraseCard(p2p: devices, phrase: devices.recoveryPhrase ?? ""))),
                ("devices", AnyView(ThisDeviceCard(p2p: devices))),
            ]
            for (name, view) in scenes {
                let png = try XCTUnwrap(Self.png(CardPage { view }, loc: loc, size: Self.cardSize), "\(name) \(lang.code)")
                XCTAssertGreaterThan(png.count, 5_000, "\(name) draws in \(lang.code)")
                if let folder { try png.write(to: folder.appendingPathComponent("player-\(name)-\(lang.code).png")) }
            }
        }
    }

    func testTheAvatarsDrawOnDarkAndLight() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let loc = Localizer(Lang.all.first { $0.code == "en" } ?? Lang.all[0])
        for (scheme, background) in [("dark", Color(red: 0.07, green: 0.07, blue: 0.08)), ("light", Color(red: 0.96, green: 0.96, blue: 0.95))] {
            let sheet = VStack(alignment: .leading, spacing: 14) {
                ForEach([48, 32, 28] as [CGFloat], id: \.self) { size in
                    HStack(spacing: 10) {
                        ForEach(Array(AvatarAnimals.names.enumerated()), id: \.offset) { index, animal in
                            FriendAvatar(url: nil, name: animal, color: Look.color(forKey: "player-\(index)"), emoji: AvatarAnimals.look.emoji(animal),
                                         status: index % 3 == 0 ? .active : index % 3 == 1 ? .online : nil, size: size)
                        }
                    }
                }
            }
            .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(background)
            let png = try XCTUnwrap(Self.png(sheet, loc: loc, size: CGSize(width: 760, height: 200)))
            XCTAssertGreaterThan(png.count, 5_000, "the avatars draw on \(scheme)")
            if let folder { try png.write(to: folder.appendingPathComponent("avatars-\(scheme).png")) }
        }
        let chooser = try XCTUnwrap(Self.png(CardPage { AvatarChooser {} }, loc: loc, size: CGSize(width: 420, height: 240)))
        XCTAssertGreaterThan(chooser.count, 5_000, "the chooser draws")
        if let folder { try chooser.write(to: folder.appendingPathComponent("avatar-chooser.png")) }
    }

    struct CardPage<Content: View>: View {
        @ViewBuilder let content: Content
        var body: some View {
            VStack(alignment: .leading) { content }.padding(DS.Space.l).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(DS.Color.background).launcherAppearance()
        }
    }

    private final class Window: NSWindow {
        init(size: NSSize) {
            super.init(contentRect: NSRect(origin: NSPoint(x: -100_000, y: -100_000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            isReleasedWhenClosed = false
            colorSpace = .sRGB
            appearance = NSAppearance(named: .darkAqua)
        }
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }

    static let networkReport = """
        Home relays
          relay.example.net: reached, 38 ms
        Relays
          relay.example.net: reached, 38 ms
          eu.relay.example.net: not reached (timed out)
        Boards
          board.example.net: reached, 52 ms
        Addresses
          192.168.1.24:41641
          203.0.113.7:41641
        Devices
          you, MacBook (3fa2c91b): connected direct, 4 ms
          Kaito, iPhone (91be04d2): connected via relay.example.net, 61 ms
          Mia (c0d417aa): not connected
        """

    static func png<V: View>(_ view: V, loc: Localizer, size: CGSize) -> Data? {
        let root = view.environmentObject(PadFocus()).environmentObject(loc).launcherDropdownHost()
            .environment(\.dsSheetMaxHeight, size.height).frame(width: size.width, height: size.height)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: size)
        let window = Window(size: size)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        let deadline = Date().addingTimeInterval(0.6)
        var previous: Data?
        var steady = 0
        var rep: NSBitmapImageRep?
        while steady < 2 && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            guard let drawn = draw(host), let bytes = drawn.bitmapData else { return nil }
            rep = drawn
            let pixels = Data(bytes: bytes, count: drawn.bytesPerRow * drawn.pixelsHigh)
            steady = pixels == previous ? steady + 1 : 0
            previous = pixels
        }
        return rep?.representation(using: .png, properties: [:])
    }

    private static func draw(_ host: NSView) -> NSBitmapImageRep? {
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep
    }
}
