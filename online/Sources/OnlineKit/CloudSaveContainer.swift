import Foundation

/// The app's own iCloud container, the cloud saves folder every game uses until the player chooses another one
/// (fork/online.md). The iPhone app reaches it through its entitlement, the Mac launcher through iCloud Drive.
public enum CloudSaveContainer {
    public static let identifier = "iCloud.io.github.lumysia.nx2apple-online"

    /// The container's Documents folder in this Mac's iCloud Drive, nil while iCloud Drive is off on this Mac.
    public static func macFolder(home: String = NSHomeDirectory(), exists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> String? {
        let drive = home + "/Library/Mobile Documents"
        guard exists(drive) else { return nil }
        return drive + "/" + identifier.replacingOccurrences(of: ".", with: "~") + "/Documents"
    }

    /// The Documents folder of the container the app is signed for, made when missing. Nil while iCloud is off on the device or
    /// the app was signed without a container. It can wait on iCloud, so it never runs on the main thread.
    public static func appFolder(fileManager: FileManager = .default) -> URL? {
        guard let root = fileManager.url(forUbiquityContainerIdentifier: nil) else { return nil }
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try? fileManager.createDirectory(at: documents, withIntermediateDirectories: true)
        return documents
    }
}

/// The iPhone app's default cloud saves folder, kept current when the iCloud account on the device changes.
@MainActor
public final class CloudSaveFolder {
    public static let shared = CloudSaveFolder()

    public private(set) var documents: URL?
    private var changed: () -> Void = {}
    private var observer: NSObjectProtocol?
    private let resolve: @Sendable () -> URL?

    init(resolve: @escaping @Sendable () -> URL? = { CloudSaveContainer.appFolder() }) {
        self.resolve = resolve
    }

    public func start(_ changed: @escaping () -> Void) {
        self.changed = changed
        observer = observer ?? NotificationCenter.default.addObserver(forName: .NSUbiquityIdentityDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    func refresh() {
        let resolve = resolve
        Task {
            let found = await Task.detached(priority: .utility) { resolve() }.value
            settle(found)
        }
    }

    func settle(_ found: URL?) {
        guard found != documents else { return }
        documents = found
        OnlineLog.note("saves", found.map { "cloud saves default to the app's iCloud folder \($0.path)" } ?? "cloud saves have no default folder: iCloud is off here or the app has no container")
        changed()
    }
}
