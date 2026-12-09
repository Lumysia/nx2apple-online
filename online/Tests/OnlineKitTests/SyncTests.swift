import XCTest
import BurrowModel
@testable import OnlineKit

@MainActor final class SyncTests: XCTestCase {
    func testThisDevicesOldMarksMoveIntoNotesOnce() {
        let notes = P2PFriends.notesToMove(nicknames: ["p1": "Mimi", "p2": "Kai", "gone": "X"], favorites: ["p1", "p3", "p3"],
                                           friends: ["p1": [:], "p2": ["nx2a.nickname": "Kay"], "p3": [:]], fields: AvatarAnimals.look.fields)
        XCTAssertEqual(notes.map { "\($0.person) \($0.key) \($0.value)" },
                       ["p1 nx2a.nickname Mimi", "p1 nx2a.favorite 1", "p3 nx2a.favorite 1"],
                       "only friends, never over a note another device set")
    }

    func testWhatFriendsSeeIsTheSameOnEveryDevice() {
        let friends = P2PFriends(showing: Person(id: "me", username: "me"))
        friends.keepSettingsHere([:])
        let saved = TestDefaults.make("sync")
        saved.set("online", forKey: "online.presence")
        let feed = OnlinePresenceFeed(p2p: friends, defaults: saved, startWait: 0)
        friends.settingsChangedElsewhere()
        XCTAssertEqual(friends.setting("nx2a.visibility"), "online", "a choice made before Burrow knew it goes to Burrow")
        friends.setSetting("nx2a.visibility", "offline")
        friends.settingsChangedElsewhere()
        XCTAssertEqual(feed.visibility, .offline, "another device's change is taken")
        feed.visibility = .playing
        XCTAssertEqual(friends.setting("nx2a.visibility"), "playing", "a change here goes to the other devices")
    }
}
