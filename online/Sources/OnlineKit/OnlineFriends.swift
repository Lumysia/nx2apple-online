import Combine
import Foundation
import BurrowModel

@MainActor
public final class OnlineFriends: ObservableObject {
    #if DEBUG
    public static let shared = ProcessInfo.processInfo.arguments.contains("--online-sample") ? sample() : OnlineFriends()
    #else
    public static let shared = OnlineFriends()
    #endif

    public var me: Person? { p2p.me }
    public var invite: String { p2p.invite }
    public var list: FriendList { p2p.list }
    public var blocked: [Person] { p2p.blocked }
    public var notice: Notice? { p2p.notice }
    @Published public private(set) var loading = false

    public let p2p: P2PFriends
    private let live: Bool
    private var watching: AnyCancellable?

    public init(p2p: P2PFriends = .shared) {
        self.p2p = p2p
        live = true
        watch()
    }

    public convenience init(showing me: Person, invite: String, list: FriendList, blocked: [Person] = []) {
        self.init(showing: P2PFriends(showing: me, list: list, blocked: blocked, invite: invite))
    }

    init(showing p2p: P2PFriends) {
        self.p2p = p2p
        live = false
        watch()
    }

    private func watch() {
        watching = p2p.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }

    public func person(_ id: String) -> Person? { p2p.person(id) }

    public func avatarURL(_ player: Person) -> URL? { p2p.picture(of: player.avatar) }

    public func reload() async {
        guard live, !loading else {
            OnlineLog.note("friends", "reload: ignored, \(live ? "already loading" : "sample")")
            return
        }
        loading = true
        defer { loading = false }
        await p2p.reload()
    }

    public func sendRequest(_ address: String) async -> Bool {
        guard live else { return false }
        return await p2p.sendRequest(invite: address)
    }

    public func perform(_ action: FriendAction, on player: Person) async {
        guard live else { return }
        await p2p.perform(action, on: player)
    }

    public func setFavorite(_ favorite: Bool, for player: Person) async {
        guard live else { return }
        p2p.setFavorite(favorite, for: player)
    }

    public func dismissNotice() {
        p2p.notice = nil
    }
}
