import Foundation
import os

@MainActor
public enum OnlineLog {
    public private(set) static var recent: [String] = []
    static let kept = 200

    public static var file: URL? = defaultFile {
        didSet { writer = nil }
    }
    private static var writer: FileHandle?

    public static func note(_ area: String, _ line: String) {
        recent.append("\(area): \(line)")
        if recent.count > kept { recent.removeFirst(recent.count - kept) }
        Logger(subsystem: "NX2Apple", category: area).notice("\(line, privacy: .public)")
        file.map { write("\(Date().formatted(.iso8601)) \(area): \(line)\n", to: $0) }
    }

    public static func clear() { recent = [] }

    public static func previous(of file: URL) -> URL {
        file.deletingPathExtension().appendingPathExtension("prev").appendingPathExtension(file.pathExtension)
    }

    private static func write(_ text: String, to file: URL) {
        if writer == nil { writer = startFile(file) }
        writer?.write(Data(text.utf8))
    }

    private static func startFile(_ file: URL) -> FileHandle? {
        let manager = FileManager.default
        let previous = previous(of: file)
        try? manager.removeItem(at: previous)
        try? manager.moveItem(at: file, to: previous)
        manager.createFile(atPath: file.path, contents: nil)
        return try? FileHandle(forWritingTo: file)
    }

    private static var defaultFile: URL? {
        #if os(iOS)
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("online-log.txt")
        #else
        nil
        #endif
    }
}
