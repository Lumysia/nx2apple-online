import BurrowKit
import XCTest
@testable import OnlineKit

/// What a player sets once and sees on all of their devices (Burrow 0.33 syncs it; the app reads and writes it there).
@MainActor final class SyncTests: XCTestCase {
    func testAFriendsLookComesFromTheirProfile() {
        XCTAssertEqual(OnlineAvatar(Profile(name: "Mio", picture: Data([0xab, 0x01]), fields: ["nx2a.animal": "Fox"])), .picture("ab01"),
                       "a picture wins over the animal")
        XCTAssertEqual(OnlineAvatar(Profile(name: "Mio", picture: nil, fields: ["nx2a.animal": "Fox"])), .animal("Fox"))
        XCTAssertNil(OnlineAvatar(Profile(name: "Mio", picture: nil, fields: [:])), "a friend on Burrow 0.32: the app's own fallback")
    }

    func testNicknameAndFavouriteAreNotesOnTheFriend() {
        var player = OnlinePlayer(key: .p2p("p1"), username: "Mio")
        P2PFriends.apply(notes: ["nx2a.nickname": "Mimi", "nx2a.favorite": "1"], to: &player)
        XCTAssertEqual(player.nickname, "Mimi")
        XCTAssertTrue(player.favorite)
        P2PFriends.apply(notes: [:], to: &player)
        XCTAssertEqual(player.nickname, "", "cleared on another device: cleared here")
        XCTAssertFalse(player.favorite)
    }

    func testThisDevicesOldMarksMoveIntoNotesOnce() {
        let notes = P2PFriends.notesToMove(nicknames: ["p1": "Mimi", "p2": "Kai", "gone": "X"], favorites: ["p1", "p3", "p3"],
                                           friends: ["p1": [:], "p2": ["nx2a.nickname": "Kay"], "p3": [:]])
        XCTAssertEqual(notes.map { "\($0.person) \($0.key) \($0.value)" },
                       ["p1 nx2a.nickname Mimi", "p1 nx2a.favorite 1", "p3 nx2a.favorite 1"],
                       "only friends, never over a note another device set")
    }

    func testWhatFriendsSeeIsTheSameOnEveryDevice() {
        let friends = P2PFriends(showing: OnlinePlayer(key: .p2p("me"), username: "me"))
        friends.localSettings = [:]
        let saved = TestDefaults.make("sync")
        saved.set("online", forKey: "online.presence")
        let feed = OnlinePresenceFeed(p2p: friends, defaults: saved, startWait: 0)
        friends.settingsChangedElsewhere()
        XCTAssertEqual(friends.setting("nx2a.visibility"), "online", "a choice made before Burrow knew it goes to Burrow")
        friends.localSettings?["nx2a.visibility"] = "offline"
        friends.settingsChangedElsewhere()
        XCTAssertEqual(feed.visibility, .offline, "another device's change is taken")
        feed.visibility = .playing
        XCTAssertEqual(friends.setting("nx2a.visibility"), "playing", "a change here goes to the other devices")
    }
}
