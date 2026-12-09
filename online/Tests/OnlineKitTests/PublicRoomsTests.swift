import XCTest
import BurrowKit
@testable import OnlineKit

@MainActor final class PublicRoomsTests: XCTestCase {
    private final class Pipe {
        var changes: AsyncStream<BurrowLobbyChange>.Iterator
        let push: AsyncStream<BurrowLobbyChange>.Continuation
        var closed = false

        init() {
            let (stream, push) = AsyncStream.makeStream(of: BurrowLobbyChange.self)
            changes = stream.makeAsyncIterator()
            self.push = push
        }
    }

    private final class Boards: LobbyBoards {
        var pipes: [Data: Pipe] = [:]
        var rounds = 0
        var stalls = false

        func watch(_ topics: [Data], on p2p: P2PFriends) async throws -> [LobbyFeed]? {
            rounds += 1
            if stalls { try await Task.sleep(for: .seconds(3600)) }
            pipes = [:]
            return topics.map { topic in
                let pipe = Pipe()
                pipes[topic] = pipe
                return LobbyFeed(next: { await pipe.changes.next() }, close: { pipe.closed = true; pipe.push.finish() })
            }
        }
    }

    private struct JoinsListed: RoomOpener {
        func open(_ opening: RoomOpening, on p2p: P2PFriends) async -> Bool { false }

        func join(_ link: String, on p2p: P2PFriends) async -> Bool { false }

        func joinPublic(_ listing: LobbyListing, titleID: String, on p2p: P2PFriends) async -> Bool {
            var room = OnlineRoom(titleID: titleID.uppercased(), code: "", hosting: false, players: 1)
            room.isPublic = true
            p2p.room = room
            return true
        }
    }

    private let scarlet = OnlineGameInfo(titleID: "0100A3D008C5C000", name: "Scarlet", version: "3.0.1",
                                         communicationIDs: ["0100A3D008C5C000", "01008F6008C5E000"])

    override func setUp() async throws {
        let scarlet = scarlet
        OnlineLibrary.lookup = { $0 == scarlet.titleID ? scarlet : nil }
    }

    override func tearDown() async throws {
        OnlineLibrary.lookup = { _ in nil }
    }

    private func listed(_ id: String, host: String, game: String, free: UInt16) -> BurrowLobbyChange {
        .listed(listing: BurrowListing(id: id, places: 4, free: free, payload: LobbyPayload(host: host, game: game, note: "Tera raid").encoded(),
                                       updated: 0, ticket: Data([1])))
    }

    private func settle(until done: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !done(), Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
    }

    func testThePanelFindsARoomOfAGameThatPlaysTogetherAndJoinsIt() async throws {
        let p2p = P2PFriends.sample(hosting: nil)
        let boards = Boards()
        p2p.lobbyBoards = boards
        p2p.roomOpener = JoinsListed()
        await p2p.watchLobby(titleID: scarlet.titleID, version: "3.0.1")
        XCTAssertEqual(p2p.lobbySearch, .searching)
        let violet = try XCTUnwrap(boards.pipes[P2PFriends.lobbyTopic(titleID: "01008F6008C5E000", version: "3.0.1")],
                                   "Scarlet's panel also watches Violet's lobby")
        XCTAssertEqual(boards.pipes.count, 2)
        violet.push.yield(listed("mio", host: "Mio", game: "Violet", free: 2))
        try await settle { !p2p.lobby.isEmpty }
        let listing = try XCTUnwrap(p2p.lobby.first)
        XCTAssertEqual([listing.host, listing.game, listing.note, listing.version], ["Mio", "Violet", "Tera raid", "3.0.1"])
        XCTAssertEqual(listing.players, 2)
        XCTAssertEqual(p2p.lobbySearch, .found(1))
        XCTAssertEqual(OnlineLibrary.versionMatch(titleID: scarlet.titleID, theirs: listing.version), .same)
        var started: [OnlineRoom] = []
        let joined = await p2p.joinPublic(listing, titleID: scarlet.titleID) { started.append($0) }
        XCTAssertTrue(joined)
        XCTAssertEqual(started.map(\.isPublic), [true], "joining starts the game in the public room")
        violet.push.yield(.gone(id: "mio"))
        try await settle { p2p.lobby.isEmpty }
        XCTAssertEqual(p2p.lobbySearch, .searching)
        p2p.stopWatchingLobby()
        XCTAssertEqual(p2p.lobbySearch, .off)
        XCTAssertTrue(violet.closed)
    }

    func testNothingFoundAfterWaitingAndRefreshSearchesAgain() async throws {
        let p2p = P2PFriends.sample(hosting: nil)
        let boards = Boards()
        p2p.lobbyBoards = boards
        p2p.lobbyPatience = .milliseconds(10)
        await p2p.watchLobby(titleID: scarlet.titleID, version: "3.0.1")
        let deadline = Date().addingTimeInterval(5)
        while p2p.lobbySearch != .nothingYet, Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(p2p.lobbySearch, .nothingYet)
        let first = Array(boards.pipes.values)
        p2p.lobbyPatience = .seconds(60)
        await p2p.refreshLobby()
        XCTAssertEqual(boards.rounds, 2)
        XCTAssertEqual(p2p.lobbySearch, .searching)
        XCTAssertTrue(first.allSatisfy(\.closed), "a refresh closes the old watches")
        p2p.stopWatchingLobby()
    }

    func testASearchThatCannotStartStillSaysNothingWasFound() async throws {
        let p2p = P2PFriends.sample(hosting: nil)
        let boards = Boards()
        boards.stalls = true
        p2p.lobbyBoards = boards
        p2p.lobbyPatience = .milliseconds(10)
        let search = Task { await p2p.watchLobby(titleID: scarlet.titleID, version: "3.0.1") }
        let deadline = Date().addingTimeInterval(5)
        while p2p.lobbySearch != .nothingYet, Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(p2p.lobbySearch, .nothingYet, "a search stuck before its watch starts is no endless spinner")
        p2p.stopWatchingLobby()
        search.cancel()
        await search.value
        XCTAssertEqual(p2p.lobbySearch, .off)
        p2p.lobbyPatience = .seconds(60)
    }
}
