#if os(iOS)
import BurrowModel
import OnlineKit
import SwiftUI
import UIKit
import XCTest
@testable import ShellUI

@MainActor final class OnlineFriendsCaptureTests: XCTestCase {
    func testTheFriendsScreensDrawOnThisDevice() throws {
        let players = [ShellPlayerProfile(id: ShellPlayerProfile.defaultID, slot: 1, name: ""),
                       ShellPlayerProfile(id: "kai", slot: 2, name: "Kai"),
                       ShellPlayerProfile(id: "mio", slot: 3, name: "Mio")]
        let sample = OnlineFriends.sample()
        let newcomer = OnlineFriends(p2p: .sampleSetup())
        let profiles = OnlineProfiles.shared
        profiles.noteCurrentPerson("sakura")
        for id in [profiles.current, ShellPlayerProfile.defaultID] { profiles.setAnimal(id, "Otter") }
        profiles.adoptOnline(name: "Sakura", picture: nil, animal: nil)
        let library = OnlineLibrary.all
        defer { OnlineLibrary.all = library }
        OnlineLibrary.all = { [OnlineGameInfo(titleID: "0400C3F00006E000", name: "Mario Kart World"),
                               OnlineGameInfo(titleID: "01006A800016E000", name: "Super Smash Bros. Ultimate")] }
        let scenes: [(String, AnyView, CGSize)] = [
            ("friends", AnyView(OnlineFriendsView(friends: sample)), Self.screen),
            ("conversation", AnyView(OnlineFriendsView(friends: sample, route: .conversation("mio"))), Self.screen),
            ("network-report", AnyView(NetworkCheckView(check: { Self.networkReport })), Self.screen),
            ("network-running", AnyView(NetworkCheckView(check: {
                try? await Task.sleep(for: .seconds(600))
                return nil
            })), Self.screen),
            ("network-none", AnyView(NetworkCheckView(check: { nil })), Self.screen),
            ("settings-online", AnyView(OnlineSettingsView {}), Self.screen),
            ("conversation-editing", AnyView(NavigationStack {
                OnlineChatView(conversation: "mio", friends: sample, editing: sample.p2p.messages(with: "mio").first { $0.edited != nil })
            }.onlineSheet("onl.chat.send")), Self.screen),
            ("group", AnyView(OnlineFriendsView(friends: sample, route: .conversation(P2PFriends.sampleGroup.conversation))), Self.screen),
            ("add-friend", AnyView(OnlineFriendsView(friends: sample, route: .addFriend)), Self.screen),
            ("setup", AnyView(OnlineFriendsView(friends: newcomer)), Self.screen),
            ("group-info", AnyView(NavigationStack {
                GroupInfoView(conversation: P2PFriends.sampleGroup.conversation, friends: sample, members: P2PFriends.sampleMembers)
            }.onlineSheet("onl.group.cancel")), Self.screen),
            ("new-group", AnyView(NewGroupSheet(friends: sample) { _ in }), Self.screen),
            ("together", AnyView(PlayTogetherInviteSheet(conversation: P2PFriends.sampleGroup.conversation, friends: sample)), Self.screen),
            ("switcher", AnyView(ProfileSwitcherView(players: players, activeSlot: 1, onSelect: { _ in }, onCreate: { _ in true },
                                                     onRename: { _, _ in true }, onRemove: { _ in }, onClose: {}, onOpenFriends: {},
                                                     onOpenProfile: {})), Self.screen),
            ("my-profile", AnyView(OnlineMyProfileView(players: players, activeSlot: 1, onSelect: { _ in }, onEdit: { _ in }, onAdd: {}, friends: sample,
                                                       presence: OnlinePresenceFeed(p2p: sample.p2p))), Self.sheet),
            ("my-profile-tall", AnyView(OnlineMyProfileView(players: players, activeSlot: 1, onSelect: { _ in }, onEdit: { _ in }, onAdd: {}, friends: sample,
                                                            presence: OnlinePresenceFeed(p2p: sample.p2p))), Self.tall),
        ]
        for (scene, view, size) in scenes {
            try Self.capture(view, size: size, name: "\(scene)-\(Self.device)")
        }
    }

    func testTheStrangersAreTheChatsOfPeopleWhoAreNotFriendsOrGroups() {
        let friends = OnlineFriends.sample()
        XCTAssertEqual(friends.strangers().map(\.person), ["stranger"])
        XCTAssertEqual(friends.p2p.directory.groups.map(\.conversation), [P2PFriends.sampleGroup.conversation])
        XCTAssertEqual(friends.p2p.unreadMessages, 6)
    }

    func testTheNetworkCheckShowsWhatCameBack() {
        XCTAssertEqual(NetworkCheckView.Outcome(nil), .unavailable)
        XCTAssertEqual(NetworkCheckView.Outcome(Self.networkReport), .report(Self.networkReport))
    }

    func testTheSampleConversationHasAnEditedAndADeletedMessage() throws {
        let messages = OnlineFriends.sample().p2p.messages(with: "mio")
        let edited = try XCTUnwrap(messages.first { $0.edited != nil })
        XCTAssertTrue(edited.canChange)
        let deleted = try XCTUnwrap(messages.first(where: \.retracted))
        XCTAssertFalse(deleted.canChange)
        XCTAssertTrue(deleted.text.isEmpty)
        XCTAssertTrue(deleted.attachments.isEmpty)
        XCTAssertFalse(messages.filter(\.mine).isEmpty)
        XCTAssertTrue(messages.filter { !$0.mine && !$0.retracted }.allSatisfy { !$0.canChange })
    }

    func testPlayTogetherDrawsOnAPhone() throws {
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        for (state, hosting) in [("start", nil), ("hosting", true)] as [(String, Bool?)] {
            let view = Form {
                RoomSectionPreview(p2p: .sample(hosting: hosting))
            }
            let host = UIHostingController(rootView: view)
            let window = UIWindow(frame: CGRect(origin: .zero, size: CGSize(width: 402, height: 874)))
            window.rootViewController = host
            window.isHidden = false
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { context in window.layer.render(in: context.cgContext) }
            window.isHidden = true
            XCTAssertGreaterThan(Self.colors(in: image), 2, "Play together (\(state)) draws")
            let png = try XCTUnwrap(image.pngData())
            if let folder {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try png.write(to: folder.appendingPathComponent("together-iphone-\(state)-\(language).png"))
            }
        }
    }

    func testPlayerSetupDrawsOnAPhone() throws {
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let devices = P2PFriends.sampleDevices()
        let scenes: [(String, AnyView)] = [
            ("setup", AnyView(Form { PlayerSetupSection(p2p: .sampleSetup()) })),
            ("link-words", AnyView(Form { PlayerSetupSection(p2p: .sampleLinking(words: true)) })),
            ("devices", AnyView(Form {
                RecoveryPhraseSection(p2p: devices, phrase: devices.recoveryPhrase ?? "")
                DevicesSection(p2p: devices)
            })),
        ]
        for (scene, view) in scenes {
            let host = UIHostingController(rootView: view)
            let window = UIWindow(frame: CGRect(origin: .zero, size: CGSize(width: 402, height: 874)))
            window.rootViewController = host
            window.isHidden = false
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            host.view.layoutIfNeeded()
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { context in window.layer.render(in: context.cgContext) }
            window.isHidden = true
            XCTAssertGreaterThan(Self.colors(in: image), 2, "player \(scene) draws")
            let png = try XCTUnwrap(image.pngData())
            if let folder {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try png.write(to: folder.appendingPathComponent("player-iphone-\(scene)-\(language).png"))
            }
        }
    }

    private struct RoomSectionPreview: View {
        let p2p: P2PFriends
        var body: some View {
            Section { RoomControls(titleID: "0400C3F00006E000", name: "Mario Kart World", play: {}, p2p: p2p) } header: {
                Text(ShellStrings.text("Play together"))
            } footer: {
                RoomFooter(titleID: "0400C3F00006E000", p2p: p2p)
            }
        }
    }

    private static let networkReport = """
    Home relays
      relay-na.example.net: reached, 38 ms
    Relays
      relay-eu.example.net: reached, 112 ms
      relay-ap.example.net: not reached (timed out)
    Boards
      board-1.example.net: reached, 54 ms
    Addresses
      192.0.2.10:51820
      [2001:db8::10]:51820
    Devices
      you, iPhone (a1b2c3d4): connected direct, 0 ms
      Mio, iPad (9f8e7d6c): connected via relay-na.example.net, 87 ms
      Kaito, MacBook Pro (11223344): not connected
    """

    private static var screen: CGSize { UIScreen.main.bounds.size }
    private static var sheet: CGSize { UIDevice.current.userInterfaceIdiom == .pad ? CGSize(width: 704, height: 1000) : screen }
    private static var tall: CGSize { CGSize(width: sheet.width, height: 1500) }
    private static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone" }

    private static func capture(_ view: AnyView, size: CGSize, name: String) throws {
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let host = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = host
        window.isHidden = false
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        host.view.layoutIfNeeded()
        let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
        var image = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        if colors(in: image) <= 3 { image = renderer.image { context in window.layer.render(in: context.cgContext) } }
        window.isHidden = true
        XCTAssertGreaterThan(colors(in: image), 3, "\(name) draws")
        let png = try XCTUnwrap(image.pngData())
        if let folder {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: folder.appendingPathComponent("\(name)-\(language).png"))
        }
    }

    private static func colors(in image: UIImage) -> Int {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return 0 }
        var seen = Set<UInt32>()
        for y in stride(from: 0, to: cg.height, by: max(cg.height / 40, 1)) {
            for x in stride(from: 0, to: cg.width, by: max(cg.width / 20, 1)) {
                let pixel = bytes + y * cg.bytesPerRow + x * cg.bitsPerPixel / 8
                seen.insert(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            }
        }
        return seen.count
    }
}
#endif
