import Foundation
import BurrowKit
import BurrowModel

/// What a device just linked shows while the player's other devices send it their chats.
public enum DeviceSync: Equatable, Sendable {
    /// Linked; chats may be arriving before another device says how many will come.
    case waiting(messages: Int, chats: Int)
    /// Another device said how many messages it sends (BurrowModel `historySync`).
    case syncing(received: Int, expected: Int, fraction: Double)
    /// Nothing arrived within `patience`: no other device answered.
    case unreachable

    public static let patience: Duration = .seconds(30)
    /// The sync ends this long after the last batch: the counts are a guide, the quiet is the bound.
    public static let quiet: Duration = .seconds(8)
}

extension P2PFriends {
    /// Links this device to the player's others, then shows the sync of their chats (`deviceSync`) until it ends or is skipped.
    public func linkThisDeviceAndSync(name: String = "") async {
        await linkThisDevice(name: name)
        guard burrow != nil else { return OnlineLog.note("sync", "link this device: not linked, no sync to show") }
        startDeviceSync()
    }

    /// The player goes on without waiting; the chats keep arriving in the background.
    public func continueWithoutWaiting() {
        OnlineLog.note("sync", "continuing without waiting for the other devices")
        endDeviceSync()
    }

    func startDeviceSync() {
        syncMessages = 0
        syncChats = []
        syncProgressSeen = false
        deviceSync = .waiting(messages: 0, chats: 0)
        OnlineLog.note("sync", "linked: waiting for the other devices' chats")
        watchDeviceSync(for: syncPatience) { [weak self] in
            guard let self, case .waiting(messages: 0, chats: _)? = self.deviceSync else { return }
            OnlineLog.note("sync", "no other device answered within \(DeviceSync.patience)")
            self.deviceSync = .unreachable
        }
    }

    func deviceSyncHeard(_ event: BurrowEvent) {
        guard let sync = deviceSync, sync != .unreachable else { return }
        switch event {
        case .history(let person, let added):
            syncMessages += Int(added)
            syncChats.insert(person)
        case .syncing:
            break
        default:
            return
        }
        if let progress = historySync {
            syncProgressSeen = true
            deviceSync = .syncing(received: progress.received, expected: progress.expected, fraction: progress.fraction)
        } else if syncProgressSeen {
            return endDeviceSync()
        } else {
            deviceSync = .waiting(messages: syncMessages, chats: syncChats.count)
        }
        watchDeviceSync(for: syncQuiet) { [weak self] in
            OnlineLog.note("sync", "the other devices went quiet, the sync is done")
            self?.endDeviceSync()
        }
    }

    func endDeviceSync() {
        syncWatch?.cancel()
        syncWatch = nil
        deviceSync = nil
    }

    private func watchDeviceSync(for wait: Duration, then: @escaping @MainActor () -> Void) {
        syncWatch?.cancel()
        syncWatch = Task { @MainActor in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            then()
        }
    }
}
