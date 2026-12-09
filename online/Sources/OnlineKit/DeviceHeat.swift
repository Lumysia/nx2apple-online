import Foundation

/// Whether the device is too hot to start a game without a word: at serious or worse iOS slows the GPU, and a long session can end with the GPU taken away.
/// Play shows a small warning while `hot` holds; the game still starts.
@MainActor
public final class DeviceHeat: ObservableObject {
    public static let shared = DeviceHeat()

    @Published public private(set) var hot: Bool
    private let state: @Sendable () -> ProcessInfo.ThermalState
    private var observer: (any NSObjectProtocol)?

    init(state: @escaping @Sendable () -> ProcessInfo.ThermalState = { ProcessInfo.processInfo.thermalState }) {
        self.state = state
        hot = Self.isHot(state())
        observer = NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        let now = Self.isHot(state())
        if now != hot { OnlineLog.note("heat", now ? "the device is thermally serious or worse: Play warns" : "the device cooled down") }
        hot = now
    }

    static func isHot(_ state: ProcessInfo.ThermalState) -> Bool {
        switch state {
        case .serious, .critical: true
        default: false
        }
    }
}
