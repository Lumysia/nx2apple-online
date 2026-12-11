import Foundation

/// The game's `DM_SAVE_SYNC_USERS` (engine patch 9013): for users 1..8, empty (the slot's own cloud file), "-" (this
/// device only, no sync) or `<stem>[:<old stem>]`, the cloud file `<stem>.dmsync`, taking over `<old stem>.dmsync`
/// while the named one is missing. The launch environment and every launcher-side cloud check read it through here.
public enum SaveSyncUsers {
    public static let key = "DM_SAVE_SYNC_USERS"

    public enum Entry: Equatable, Sendable {
        case slotName
        case off
        case named(String, old: String?)
    }

    public static func entry(slot: Int, in value: String?) -> Entry {
        guard let value, (1...8).contains(slot) else { return .slotName }
        let entries = value.split(separator: ",", omittingEmptySubsequences: false)
        guard slot <= entries.count else { return .slotName }
        let raw = String(entries[slot - 1])
        if raw == "-" { return .off }
        let parts = raw.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let stem = parts.first, valid(stem) else { return .slotName }
        return .named(stem, old: parts.count > 1 && valid(parts[1]) ? parts[1] : nil)
    }

    public static func text(_ entry: Entry) -> String {
        switch entry {
        case .slotName: ""
        case .off: "-"
        case .named(let stem, let old): old.map { stem + ":" + $0 } ?? stem
        }
    }

    public static func value(_ entries: [Entry]) -> String {
        var texts = entries.prefix(8).map(text)
        while texts.last == "" { texts.removeLast() }
        return texts.joined(separator: ",")
    }

    /// The name of the cloud file a slot's save syncs with in the game's cloud folder `dir`: `slotName` when the value leaves
    /// it to the slot, nil when the slot does not sync.
    public static func fileName(slot: Int, value: String?, slotName: String, in dir: URL, fileManager fm: FileManager = .default) -> String? {
        switch entry(slot: slot, in: value) {
        case .slotName:
            return slotName
        case .off:
            return nil
        case .named(let stem, let old):
            let named = stem + ".dmsync"
            guard let old, !fm.fileExists(atPath: dir.appendingPathComponent(named).path),
                  fm.fileExists(atPath: dir.appendingPathComponent(old + ".dmsync").path) else { return named }
            return old + ".dmsync"
        }
    }

    static func valid(_ stem: String) -> Bool {
        (1...40).contains(stem.count) && stem.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }
}
