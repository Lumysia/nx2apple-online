import XCTest
import SwiftUI
import AppKit
@testable import NXCore
@testable import NXLauncher
@testable import NXModel
@testable import NXOnline
import BurrowModel
@testable import OnlineKit

@MainActor final class ChatCaptureTests: XCTestCase {
    static let windowSizes = [CGSize(width: 1000, height: 640), CGSize(width: 1440, height: 900)]

    func testFriendsAndTheFriendPageDrawInEveryLanguage() throws {
        NSApplication.shared.setActivationPolicy(.accessory)
        let folder = ProcessInfo.processInfo.environment["NX_ONLINE_CAPTURE_DIR"].map(URL.init(fileURLWithPath:))
        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let friends = OnlineFriends.sample()
        let friend = try XCTUnwrap(friends.list.friends.first)
        let person = friend.id
        XCTAssertNotNil(friends.person(person))
        let chatting = OnlineNavigation()
        chatting.chat = person
        let adding = OnlineNavigation()
        adding.adding = true
        let kart = ChatGroup(id: "kart", conversation: "kart-chat", name: "Kart night", role: .admin, members: 4)
        let now = Date()
        let kartChat = [
            ChatMessage(id: "1", seq: 1, author: "mio", mine: false, sent: now.addingTimeInterval(-900), text: "Kart night at 9?"),
            ChatMessage(id: "2", seq: 2, author: "mio", mine: false, sent: now.addingTimeInterval(-880), text: "", retracted: true),
            ChatMessage(id: "3", seq: 3, author: "kaito", mine: false, sent: now.addingTimeInterval(-600), text: "I'm in, bringing two pads", edited: now.addingTimeInterval(-500)),
            ChatMessage(id: "4", seq: 4, author: "sakura", mine: true, sent: now.addingTimeInterval(-300), text: "Opening a room now"),
            ChatMessage(id: "5", seq: 5, author: "sakura", mine: true, sent: now.addingTimeInterval(-290), text: "nx2a-online://room/0400C3F00006E000/K7P4-QX2M-9TDA")
        ]
        let me = try XCTUnwrap(friends.p2p.savedMessages)
        let note = ChatMessage(id: "6", seq: 1, author: me, mine: true, sent: now.addingTimeInterval(-120), text: "Raid den seed: 4471")
        friends.p2p.showSample(chats: friends.p2p.chats.merging(["kart-chat": kartChat, me: [note]]) { $1 },
                               conversations: friends.p2p.chatList + [ChatConversation(person: me, unread: 0, last: note, muted: false)], groups: [kart])
        let members = [ChatGroupMember(person: "sakura", role: .admin, friend: false), ChatGroupMember(person: "mio", role: .inviter, friend: true),
                       ChatGroupMember(person: "kaito", role: .member, friend: true), ChatGroupMember(person: "lumi", role: .reader, friend: false)]
        let grouping = OnlineNavigation()
        grouping.chat = "kart-chat"
        let saving = OnlineNavigation()
        saving.chat = me
        for lang in Lang.all {
            let loc = Localizer(lang)
            for size in Self.windowSizes {
                for (state, navigation) in [("chat", chatting), ("add", adding), ("group", grouping), ("saved", saving)] {
                    let png = try XCTUnwrap(FriendsCaptureTests.png(FriendsPage(friends: friends, navigation: navigation, games: [OnlineGame(titleID: "0400C3F00006E000", name: "Mario Kart World")]), loc: loc, size: size), lang.code)
                    XCTAssertGreaterThan(png.count, 5_000, "Friends (\(state)) draws in \(lang.code)")
                    if let folder { try png.write(to: folder.appendingPathComponent("friends-\(state)-\(Int(size.width))-\(lang.code).png")) }
                }
            }
            let groupPage = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage {
                GroupPage(friends: friends, group: kart, navigation: OnlineNavigation(), showing: members)
            }, loc: loc, size: CGSize(width: 1000, height: 900)), lang.code)
            let newGroup = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage {
                NewGroupSheet(friends: friends, navigation: OnlineNavigation())
            }, loc: loc, size: CGSize(width: 640, height: 640)), lang.code)
            XCTAssertGreaterThan(groupPage.count, 5_000, "the group page draws in \(lang.code)")
            XCTAssertGreaterThan(newGroup.count, 5_000, "New group draws in \(lang.code)")
            if let folder {
                try groupPage.write(to: folder.appendingPathComponent("group-page-\(lang.code).png"))
                try newGroup.write(to: folder.appendingPathComponent("group-new-\(lang.code).png"))
            }
            let page = FriendProfilePage(friends: friends, target: OnlineNavigation.Profile(person: friend.id, fallback: nil))
            let profile = try XCTUnwrap(FriendsCaptureTests.png(FriendsCaptureTests.CardPage { page }, loc: loc, size: CGSize(width: 1000, height: 900)), lang.code)
            XCTAssertGreaterThan(profile.count, 5_000, "the friend page draws in \(lang.code)")
            if let folder { try profile.write(to: folder.appendingPathComponent("friend-\(lang.code).png")) }
        }
    }

    func testARoomLinkInAMessageShowsAsAnInvite() {
        XCTAssertEqual(RoomInvite.read("come play nx2a-online://room/0100F2C0115B6000/K7P4-QX2M-9TDA now")?.link,
                       "nx2a-online://room/0100F2C0115B6000/K7P4-QX2M-9TDA")
        XCTAssertNil(RoomInvite.read("no link here"))
        XCTAssertNil(RoomInvite.read("nx2a-online://friend/abc"))
    }

    func testFileSizesAndPlayTimesRead() {
        XCTAssertEqual(AudioPlayback.clock(75), "1:15")
        XCTAssertEqual(AudioPlayback.clock(3725), "1:02:05")
        XCTAssertEqual(AudioPlayback.clock(.nan), "0:00")
        XCTAssertFalse(ChatFormat.size(25 * 1024 * 1024).isEmpty)
    }
}
