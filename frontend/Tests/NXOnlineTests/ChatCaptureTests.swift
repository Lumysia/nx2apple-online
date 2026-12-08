import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
@testable import OnlineKit

@MainActor final class ChatCaptureTests: XCTestCase {
    static let windowSizes = [CGSize(width: 1000, height: 640), CGSize(width: 1440, height: 900)]

    func testFriendsAndTheFriendPageDrawInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let friends = OnlineFriends.sample()
        let friend = try XCTUnwrap(friends.list.friends.first { $0.key.p2p != nil })
        let person = try XCTUnwrap(friend.key.p2p)
        XCTAssertNotNil(friends.player(person: person))
        let chatting = OnlineNavigation()
        chatting.chat = person
        let adding = OnlineNavigation()
        adding.adding = true
        friends.p2p.groups = [ChatGroup(id: "kart", conversation: "kart-chat", name: "Kart night", role: .admin, members: 4)]
        let grouping = OnlineNavigation()
        grouping.chat = "kart-chat"
        for lang in Lang.all {
            let loc = Localizer(lang)
            for size in Self.windowSizes {
                for (state, navigation) in [("chat", chatting), ("add", adding), ("group", grouping)] {
                    let png = try XCTUnwrap(FriendsCaptureTests.png(FriendsPage(friends: friends, navigation: navigation, games: [OnlineGame(titleID: "0400C3F00006E000", name: "Mario Kart World")]), loc: loc, size: size), lang.code)
                    XCTAssertGreaterThan(png.count, 5_000, "Friends (\(state)) draws in \(lang.code)")
                    if let folder { try png.write(to: folder.appendingPathComponent("friends-\(state)-\(Int(size.width))-\(lang.code).png")) }
                }
            }
            let page = FriendProfilePage(friends: friends, target: OnlineNavigation.Profile(key: friend.key, fallback: nil))
            let profile = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage { page }, loc: loc, size: CGSize(width: 1000, height: 900)), lang.code)
            XCTAssertGreaterThan(profile.count, 5_000, "the friend page draws in \(lang.code)")
            if let folder { try profile.write(to: folder.appendingPathComponent("friend-\(lang.code).png")) }
        }
    }

    func testARoomLinkInAMessageOffersToJoin() {
        XCTAssertEqual(ChatInvite.room(in: "come play nx2a-online://room/0100F2C0115B6000/K7P4-QX2M-9TDA now"),
                       "nx2a-online://room/0100F2C0115B6000/K7P4-QX2M-9TDA")
        XCTAssertNil(ChatInvite.room(in: "no link here"))
        XCTAssertNil(ChatInvite.room(in: "nx2a-online://friend/abc"))
    }

    func testFileSizesAndPlayTimesRead() {
        XCTAssertEqual(AudioPlayback.clock(75), "1:15")
        XCTAssertEqual(AudioPlayback.clock(3725), "1:02:05")
        XCTAssertEqual(AudioPlayback.clock(.nan), "0:00")
        XCTAssertFalse(ChatFormat.size(25 * 1024 * 1024).isEmpty)
    }
}
