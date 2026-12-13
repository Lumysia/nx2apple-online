import BurrowModel
import Foundation

enum GameFriends {
    static let fileName = "game-friends.tsv"

    static func lines(_ friends: [Person], inRoom: [RoomMember]) -> String {
        let seats = Dictionary(grouping: inRoom, by: \.person)
        return friends.map { friend in
            let members = seats[friend.id]
            let status = members != nil ? 2 : friend.status == .offline ? 0 : 1
            let accounts = members?.map(\.networkAccountID) ?? [VlanBridge.networkAccountID(person: friend.id)]
            let fields = [String(status), friend.favorite ? "1" : "0", nickname(friend.displayName)].joined(separator: "\t")
            return accounts.map { "\($0)\t\(fields)\n" }.joined()
        }.joined()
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
    static func write(_ friends: [Person], inRoom: [RoomMember], in folder: URL) -> URL? {
        let url = folder.appendingPathComponent(fileName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(lines(friends, inRoom: inRoom).utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
