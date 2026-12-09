import Combine
import XCTest
@testable import OnlineKit

@MainActor final class RoomFlowTests: XCTestCase {
    private let game = "0400C3F00006E000"

    override func setUp() async throws {
        OnlineLog.clear()
    }

    private func friend(_ person: String, name: String, room: String? = nil, titleID: String = "0400C3F00006E000") -> OnlinePlayer {
        OnlinePlayer(key: .p2p(person), username: name, name: name,
                     presence: room == nil ? OnlinePresence(status: .online) : OnlinePresence(status: .playing, titleID: titleID, game: "Pokémon Violet", room: room))
    }

    private func me() -> OnlinePlayer {
        OnlinePlayer(key: .p2p("sakura"), username: "Sakura", name: "Sunny Otter", color: "#AABBCC", avatar: .animal("Otter"))
    }

    func testTheRoomForAGameIsReadTheSameWayEverywhere() throws {
        let p2p = P2PFriends.sample(hosting: true)
        XCTAssertNotNil(p2p.room(for: game))
        XCTAssertNotNil(p2p.room(for: game.lowercased()), "title ids from the library may be lower case")
        XCTAssertNil(p2p.room(for: "0100A3D008C5C000"))
        XCTAssertEqual(p2p.invitableRoom?.code, "K7P4-QX2M-9TDA")
        var listed = try XCTUnwrap(p2p.room)
        listed.isPublic = true
        listed.code = ""
        p2p.room = listed
        XCTAssertNotNil(p2p.room(for: game))
        XCTAssertNil(p2p.invitableRoom, "a public room has no link to send")
    }

    func testLeavingFromAnyEntryPointClearsTheRoomEveryViewReads() {
        let p2p = P2PFriends.sample(hosting: false)
        XCTAssertNotNil(p2p.room(for: game))
        p2p.leaveRoom()
        XCTAssertNil(p2p.room)
        XCTAssertNil(p2p.room(for: game))
        XCTAssertNil(p2p.invitableRoom)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: leaving the room for \(game)") })
    }

    func testClosingAHostedRoomSaysSo() {
        let p2p = P2PFriends.sample(hosting: true)
        p2p.leaveRoom()
        XCTAssertNil(p2p.room)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: closing the room for \(game)") })
    }

    func testJoiningTheRoomYouAreInChangesNothing() async throws {
        let p2p = P2PFriends.sample(hosting: true)
        let room = try XCTUnwrap(p2p.room)
        let joined = await p2p.joinRoom(room.link.lowercased())
        XCTAssertTrue(joined)
        XCTAssertEqual(p2p.room, room, "the host is not taken out of its own room by its own link")
        XCTAssertEqual(p2p.roomActivity, .idle)
        XCTAssertTrue(OnlineLog.recent.contains("rooms: join \(game): already in this room"))
    }

    func testABadLinkSaysWhyAndLeavesTheRoomAlone() async throws {
        let p2p = P2PFriends.sample(hosting: false)
        let room = try XCTUnwrap(p2p.room)
        let joined = await p2p.joinRoom("nx2a-online://room/nope/1234")
        XCTAssertFalse(joined)
        XCTAssertEqual(p2p.notice, .noRoom)
        XCTAssertEqual(p2p.room, room)
        XCTAssertTrue(OnlineLog.recent.contains("rooms: join: not a room link or code"))
    }

    func testOpeningWithoutAnOpenPlayerSaysWhyAndStaysInTheRoom() async throws {
        let p2p = P2PFriends.sample(hosting: false)
        let room = try XCTUnwrap(p2p.room)
        let opened = await p2p.hostRoom(titleID: "0100a3d008c5c000", game: "Clubhouse Games")
        XCTAssertFalse(opened)
        XCTAssertEqual(p2p.notice, .unreachable)
        XCTAssertEqual(p2p.room, room, "a room that could not open does not cost the one the player is in")
        XCTAssertEqual(p2p.roomActivity, .idle)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: open 0100A3D008C5C000: the online player is not open") })
    }

    func testAJoinWithoutAPlayerWaitsForTheSetup() async {
        let p2p = P2PFriends.sampleSetup()
        let link = OnlineRoom(titleID: game, code: "K7P4-QX2M-9TDA", hosting: false, players: 1).link
        let joined = await p2p.joinRoom(link)
        XCTAssertFalse(joined)
        XCTAssertEqual(p2p.awaitingPlayer, link)
        XCTAssertEqual(p2p.notice, .needsPlayer)
        XCTAssertTrue(OnlineLog.recent.contains("rooms: join \(game): waits for the player to be made"))
    }

    func testASecondRoomActionWhileOneRunsIsRefusedAndLogged() async {
        let p2p = P2PFriends.sample(hosting: nil)
        p2p.roomActivity = .joining(titleID: game)
        XCTAssertTrue(p2p.roomBusy)
        XCTAssertEqual(p2p.roomActivity.titleID, game)
        let opened = await p2p.hostRoom(titleID: game)
        XCTAssertFalse(opened)
        XCTAssertEqual(p2p.roomActivity, .joining(titleID: game), "the running join keeps its state")
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: opening(titleID: \"\(game)\") ignored") })
    }

    func testAFriendsRoomIsJoinableUnlessItIsTheRoomYouAreIn() throws {
        let p2p = P2PFriends.sample(hosting: true)
        let mine = try XCTUnwrap(p2p.room?.link)
        let other = OnlineRoom(titleID: game, code: "AAAA-BBBB-CCCC", hosting: false, players: 1).link
        XCTAssertNil(p2p.joinableRoom(of: friend("mio", name: "Mio", room: mine)))
        XCTAssertNil(p2p.joinableRoom(of: friend("mio", name: "Mio", room: mine.lowercased())))
        XCTAssertEqual(p2p.joinableRoom(of: friend("kai", name: "Kai", room: other)), other)
        XCTAssertNil(p2p.joinableRoom(of: friend("haru", name: "Haru")))
        p2p.leaveRoom()
        XCTAssertEqual(p2p.joinableRoom(of: friend("mio", name: "Mio", room: mine)), mine, "after leaving, the friend's room is joinable again")
    }

    func testEveryBadgeCountsRequestsChatsAndTheRoomChat() throws {
        let p2p = P2PFriends(showing: me(), list: FriendList(friends: [friend("mio", name: "Mio")], requests: [friend("kai", name: "Kai")]))
        p2p.chatList = [ChatConversation(person: "mio", unread: 2, last: nil, muted: false, readBy: [:]),
                        ChatConversation(person: "spam", unread: 5, last: nil, muted: true, readBy: [:])]
        let seen = RoomChatSeen()
        XCTAssertEqual(p2p.attentionCount(seen), 3, "one request, two unread messages, muted chats never count")
        let room = try XCTUnwrap(P2PFriends.sample(hosting: false).room)
        p2p.room = room
        let roomUnread = room.lines.filter { $0.slot != room.me?.slot }.count
        XCTAssertEqual(p2p.roomChatUnread(seen), roomUnread)
        XCTAssertEqual(p2p.attentionCount(seen), 3 + roomUnread)
        seen.read(room)
        XCTAssertEqual(p2p.attentionCount(seen), 3)
    }

    func testAnOpenedRoomStartsTheGameThroughTheLauncher() throws {
        let saved = (OnlineLinks.play, OnlineLibrary.lookup, OnlineLibrary.all)
        defer { OnlineLinks.play = saved.0; OnlineLibrary.lookup = saved.1; OnlineLibrary.all = saved.2 }
        var started: [String] = []
        OnlineLinks.play = { started.append($0) }
        let violet = OnlineGameInfo(titleID: "01008F6008C5E000", name: "Pokémon Violet", communicationIDs: ["01008F6008C5E000", "0100A3D008C5C000"])
        OnlineLibrary.lookup = { $0 == violet.titleID ? violet : nil }
        OnlineLibrary.all = { [violet] }
        let p2p = P2PFriends(showing: me())
        p2p.room = OnlineRoom(titleID: "0100A3D008C5C000", code: "K7P4", hosting: true, players: 1)
        let room = try XCTUnwrap(p2p.room)
        XCTAssertTrue(room.isFor("01008F6008C5E000"))
        XCTAssertTrue(OnlineLinks.playRoom(room))
        XCTAssertEqual(started, ["01008F6008C5E000"], "the room's game, or the owned game of its pair, starts in the room")
        OnlineLinks.play = nil
        XCTAssertFalse(OnlineLinks.playRoom(room))
    }

    func testARoomClosesFromAnywhereAndAsksOnlyWhileAGamePlaysOnlineInIt() {
        let p2p = P2PFriends.sample(hosting: true)
        XCTAssertNotNil(p2p.room)
        XCTAssertFalse(p2p.gameOnlineInRoom)
        XCTAssertTrue(p2p.endRoom(confirmed: false), "no game online in the room: it closes at once")
        XCTAssertNil(p2p.room)
        XCTAssertTrue(p2p.endRoom(confirmed: false), "nothing open is nothing to ask about")
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("rooms: end room: no room open") })
    }

    func testOwnRowInARoomShowsThePlayersOwnLook() throws {
        let p2p = P2PFriends(showing: me(), list: FriendList(friends: [friend("kaito", name: "Kaito")]))
        p2p.room = P2PFriends.sample(hosting: true).room
        let room = try XCTUnwrap(p2p.room)
        let mine = try XCTUnwrap(room.me)
        let shown = p2p.player(for: mine)
        XCTAssertEqual(shown.color, "#AABBCC")
        XCTAssertEqual(shown.avatar, .animal("Otter"))
        XCTAssertEqual(p2p.player(person: "kaito")?.displayName, "Kaito")
        XCTAssertNil(p2p.player(person: "stranger"))
        let stranger = p2p.player(for: RoomMember(person: "stranger", name: "Nao", host: false, connected: true, slot: 5))
        XCTAssertEqual(stranger.ownName, "Nao")
    }

    func testFriendsReadsThePlayerWithoutACopy() {
        let p2p = P2PFriends(showing: me(), list: FriendList(friends: [friend("mio", name: "Mio")]))
        let friends = OnlineFriends(showing: p2p, me: me(), invite: "nx2a-online://friend/x", blocked: [])
        var changed = 0
        let watch = friends.objectWillChange.sink { _ in changed += 1 }
        p2p.notice = .roomClosed
        XCTAssertEqual(friends.notice, .roomClosed, "no run loop turn between the player and the friends list")
        XCTAssertEqual(friends.list.friends.map(\.displayName), ["Mio"])
        XCTAssertEqual(friends.invite, "nx2a-online://friend/x")
        XCTAssertEqual(friends.player(person: "sakura")?.name, "Sunny Otter")
        XCTAssertGreaterThan(changed, 0)
        watch.cancel()
    }

    func testARoomLinkThatJoinsNothingSaysWhy() async {
        let p2p = P2PFriends.sample(hosting: nil)
        await OnlineLinks.join("nx2a-online://friend/abc", friends: p2p)
        XCTAssertNil(p2p.room)
        XCTAssertTrue(OnlineLog.recent.contains { $0.hasPrefix("links: room link: not joined") })
    }

    func testSwitchingPlayerLeavesTheRoomAndBindsTheLastChoice() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("flow-\(UUID().uuidString)")
        let p2p = P2PFriends.sample(hosting: true)
        let profiles = OnlineProfiles(defaults: TestDefaults.make("switch"), root: root, p2p: p2p)
        profiles.add("kid", mode: .local)
        profiles.add("guest", mode: .online)
        let first = Task { await profiles.switchTo("kid") }
        await Task.yield()
        let second = Task { await profiles.switchTo("guest") }
        await first.value
        await second.value
        XCTAssertEqual(profiles.current, "guest")
        XCTAssertEqual(p2p.folder, profiles.folder("guest"), "the identity open is the profile that plays")
        XCTAssertFalse(p2p.offline)
        XCTAssertNil(p2p.room, "a switch leaves the room")
        XCTAssertNil(p2p.me)
        XCTAssertTrue(p2p.list.friends.isEmpty)
        await profiles.switchTo("kid")
        XCTAssertTrue(p2p.offline)
        XCTAssertEqual(p2p.folder, profiles.folder("kid"))
    }
}
