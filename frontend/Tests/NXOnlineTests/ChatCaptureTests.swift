import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
import NextendoKit

@MainActor final class ChatCaptureTests: XCTestCase {
    func testChatsAndTheFriendPageDrawInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        let friends = OnlineFriends.sample()
        let friend = try XCTUnwrap(friends.list.friends.first { $0.key.p2p != nil })
        let person = try XCTUnwrap(friend.key.p2p)
        XCTAssertNotNil(friends.player(person: person))
        let navigation = OnlineNavigation()
        navigation.chat = person
        for lang in Lang.all {
            let loc = Localizer(lang)
            let chats = try XCTUnwrap(FriendsCaptureTests.png(ChatsPage(friends: friends, navigation: navigation), loc: loc,
                                                              size: CGSize(width: 1000, height: 640)), lang.code)
            XCTAssertGreaterThan(chats.count, 5_000, "Chats draws in \(lang.code)")
            let page = FriendProfilePage(friends: friends, target: OnlineNavigation.Profile(key: friend.key, fallback: nil),
                                         games: [OnlineGame(titleID: "0100000000000000", name: "Example")])
            let profile = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage { page }, loc: loc, size: CGSize(width: 1000, height: 900)), lang.code)
            XCTAssertGreaterThan(profile.count, 5_000, "the friend page draws in \(lang.code)")
            if let folder {
                try chats.write(to: folder.appendingPathComponent("chats-\(lang.code).png"))
                try profile.write(to: folder.appendingPathComponent("friend-\(lang.code).png"))
            }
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
