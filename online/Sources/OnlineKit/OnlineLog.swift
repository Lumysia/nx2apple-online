import Foundation
import os

@MainActor
public enum OnlineLog {
    public private(set) static var recent: [String] = []
    static let kept = 200

    public static func note(_ area: String, _ line: String) {
        recent.append("\(area): \(line)")
        if recent.count > kept { recent.removeFirst(recent.count - kept) }
        Logger(subsystem: "NX2Apple", category: area).notice("\(line, privacy: .public)")
    }

    public static func clear() { recent = [] }
}
