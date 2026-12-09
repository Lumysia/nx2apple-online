import Foundation

public enum OnlineStores {
    public static func appFolder(bundle: Bundle = .main) -> URL {
        #if os(macOS)
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent(bundle.bundleIdentifier ?? "OnlineKit")
        #else
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #endif
    }

    /// Where the app's logs go: `~/Library/Logs/<bundle id>` on a Mac, the app's Documents (next to its game logs) elsewhere.
    public static func logFolder(bundle: Bundle = .main) -> URL {
        #if os(macOS)
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        return library.appendingPathComponent("Logs").appendingPathComponent(bundle.bundleIdentifier ?? "OnlineKit")
        #else
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        #endif
    }
}
