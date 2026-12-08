import Combine
import Foundation
import BurrowKit

@MainActor
public final class OnlineFriends: ObservableObject {
    #if DEBUG
    public static let shared = ProcessInfo.processInfo.arguments.contains("--online-sample") ? sample() : OnlineFriends()
    #else
    public static let shared = OnlineFriends()
    #endif

    @Published public private(set) var me: OnlinePlayer?
    @Published public private(set) var invite = ""
    @Published public private(set) var list = FriendList()
    @Published public private(set) var blocked: [OnlinePlayer] = []
    @Published public private(set) var loading = false
    @Published public private(set) var notice: OnlineNotice?

    public let p2p: P2PFriends
    private let live: Bool
    private var watching: AnyCancellable?

    public init(p2p: P2PFriends = .shared) {
        self.p2p = p2p
        live = true
        watching = p2p.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.gather() }
        gather()
    }

    public convenience init(showing me: OnlinePlayer, invite: String, list: FriendList, blocked: [OnlinePlayer] = []) {
        self.init(showing: P2PFriends(showing: me, list: list), me: me, invite: invite, blocked: blocked)
    }

    init(showing p2p: P2PFriends, me: OnlinePlayer, invite: String, blocked: [OnlinePlayer] = []) {
        self.p2p = p2p
        live = false
        self.me = me
        self.invite = invite
        list = p2p.list
        self.blocked = blocked
    }

    public func avatarURL(_ player: OnlinePlayer) -> URL? { p2p.picture(of: player.avatar) }

    public func reload() async {
        guard live, !loading else { return }
        loading = true
        defer { loading = false }
        await p2p.reload()
    }

    public func sendRequest(_ address: String) async -> Bool {
        guard live else { return false }
        return await p2p.sendRequest(invite: address)
    }

    public func perform(_ action: FriendAction, on player: OnlinePlayer) async {
        guard live else { return }
        await p2p.perform(action, on: player)
    }

    public func setFavorite(_ favorite: Bool, for player: OnlinePlayer) async {
        guard live else { return }
        p2p.setFavorite(favorite, for: player)
    }

    public func dismissNotice() {
        p2p.notice = nil
    }

    private func gather() {
        me = p2p.me
        invite = p2p.invite
        list = p2p.list
        blocked = p2p.blocked
        notice = p2p.notice
    }
}
