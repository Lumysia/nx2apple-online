import SwiftUI

/// Every copy button: after a copy it says so with a check for two seconds, then reads as before. The copy itself may come
/// from the button or from elsewhere (a controller's activate): `CopyFeedback.flash` is what shows it.
@MainActor final class CopyFeedback: ObservableObject {
    static let shared = CopyFeedback()
    static var shownFor: UInt64 = 2_000_000_000

    @Published private(set) var shown: String?
    private var reset: Task<Void, Never>?

    func flash(_ id: String) {
        shown = id
        reset?.cancel()
        reset = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.shownFor)
            if !Task.isCancelled { self?.shown = nil }
        }
    }
}

struct CopyButton: View {
    let id: String
    let title: String
    let copiedTitle: String
    let fills: Bool
    let action: () -> Void
    @ObservedObject private var feedback = CopyFeedback.shared

    init(id: String, title: String, copiedTitle: String, fills: Bool = false, action: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.copiedTitle = copiedTitle
        self.fills = fills
        self.action = action
    }

    var body: some View {
        let copied = feedback.shown == id
        Button(action: action) {
            Label(copied ? copiedTitle : title, systemImage: copied ? "checkmark" : "doc.on.doc")
                .frame(maxWidth: fills ? .infinity : nil, minHeight: fills ? 26 : nil)
        }
    }
}
