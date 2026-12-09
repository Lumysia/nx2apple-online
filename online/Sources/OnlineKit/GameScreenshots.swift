import Foundation

public enum GameScreenshots {
    public static var folder: URL {
        #if os(macOS)
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/nxnative", isDirectory: true)
        #else
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("album", isDirectory: true)
        #endif
    }

    static let kinds: Set<String> = ["png", "jpg", "jpeg", "heic"]

    public static func recent(limit: Int = 24, in folder: URL = folder) -> [URL] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isDirectoryKey]
        let top = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        var files: [URL] = []
        for item in top {
            if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                files += (try? fm.contentsOfDirectory(at: item, includingPropertiesForKeys: keys)) ?? []
            } else {
                files.append(item)
            }
        }
        let shots = files.filter { kinds.contains($0.pathExtension.lowercased()) }.map { file in
            (file, (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }
        return shots.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }
}
