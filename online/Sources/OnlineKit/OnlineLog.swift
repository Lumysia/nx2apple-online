import Foundation
#if canImport(os)
import os
#endif

@MainActor
public enum OnlineLog {
    public private(set) static var recent: [String] = []
    static let kept = 200

    public static func note(_ area: String, _ line: String) {
        recent.append("\(area): \(line)")
        if recent.count > kept { recent.removeFirst(recent.count - kept) }
        #if canImport(os)
        Logger(subsystem: "NX2Apple", category: area).notice("\(line, privacy: .public)")
        #endif
    }

    public static func clear() { recent = [] }
}
