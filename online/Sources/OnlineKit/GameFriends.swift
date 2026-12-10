import BurrowModel
import Foundation

enum GameFriends {
    static let fileName = "game-friends.tsv"
    static let offlineFileName = "game-friends-offline.tsv"

    static func lines(_ friends: [Person], inRoom: Set<String>) -> String {
        friends.compactMap { friend -> String? in
            let person = friend.id
            let status = inRoom.contains(person) ? 2 : friend.status == .offline ? 0 : 1
            return [VlanBridge.networkAccountID(person: person), String(status), friend.favorite ? "1" : "0", nickname(friend.displayName)]
                .joined(separator: "\t")
        }
        .map { $0 + "\n" }
        .joined()
    }

    static func nickname(_ name: String) -> String {
        var kept = ""
        for character in name where !character.isNewline && character != "\t" {
            guard kept.utf8.count + String(character).utf8.count <= 32 else { break }
            kept.append(character)
        }
        return kept
    }

    @discardableResult
    static func write(_ friends: [Person], inRoom: Set<String>, in folder: URL, named name: String = fileName) -> URL? {
        let url = folder.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(lines(friends, inRoom: inRoom).utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
