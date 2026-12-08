import Foundation
import BurrowKit

public enum RelayAdded: Equatable, Sendable {
    case added
    case notAnAddress
    case already
    case unreachable(String)
}

extension P2PFriends {
    /// Adds a relay or board after checking it answers (unless `anyway`), then uses it at once.
    public func addRelay(_ text: String, _ kind: OnlineRelays.Kind, anyway: Bool = false) async -> RelayAdded {
        let relays = OnlineRelays.shared
        guard let url = OnlineRelays.address(text, kind) else { return .notAnAddress }
        if relays.contains(url, kind) { return .already }
        if !anyway, let burrow {
            let probe = kind == .relay ? await burrow.probeRelay(url: url) : await burrow.probeBoard(url: url)
            if !probe.reached { return .unreachable(probe.note) }
        }
        relays.set(relays.list(kind) + [url], kind)
        await applyRelays()
        return .added
    }

    public func removeRelay(_ url: String, _ kind: OnlineRelays.Kind) async {
        let relays = OnlineRelays.shared
        guard relays.canRemove(kind) else { return }
        relays.set(relays.list(kind).filter { !OnlineRelays.same($0, url) }, kind)
        await applyRelays()
    }

    public func restoreRelays(_ kind: OnlineRelays.Kind) async {
        let relays = OnlineRelays.shared
        relays.set(relays.defaults(kind), kind)
        await applyRelays()
    }

    private func applyRelays() async {
        guard let burrow else { return }
        let relays = OnlineRelays.shared
        await work { try await burrow.setNetwork(relays: relays.list(.relay), nostr: relays.list(.board)) }
    }
}
