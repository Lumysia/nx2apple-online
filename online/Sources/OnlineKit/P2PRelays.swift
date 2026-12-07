import Foundation

public enum P2PRelays {
    public static let fileName = "online-server.json"

    public static func load(in folder: URL = OnlineStores.appFolder()) -> [String]? {
        let file = folder.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: file),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let relays = object["relays"] as? [String] else { return nil }
        return relays.allSatisfy({ $0.hasPrefix("https://") || $0.hasPrefix("http://") }) ? relays : nil
    }
}
