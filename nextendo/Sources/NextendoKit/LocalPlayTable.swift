import Foundation

public enum LocalPlayTable {
    public static let json = #"""
{
  "version": "2026-12-07.1",
  "shapes": ["u8", "bool", "i32", "u32", "u64", "zero", "uid_id"],
  "entries": [
    {"symbol": "_ZN2nn7friends13GetFriendListEPiPNS0_6FriendERKNS_7account3UidEiiRKNS0_12FriendFilterE", "modes": ["vlan"], "result": 0,
     "out": [{"arg": 0, "type": "i32", "value": 0}], "why": "a console with a linked account lists its friends: an empty list, not a failure (Clubhouse Games stops here)"}
  ]
}
"""#

    public static func files(in folder: URL) -> (table: URL, override: URL) {
        let table = folder.appendingPathComponent("localplay-table.json")
        if (try? String(contentsOf: table, encoding: .utf8)) != json {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? json.write(to: table, atomically: true, encoding: .utf8)
        }
        return (table, folder.appendingPathComponent("localplay.json"))
    }
}
