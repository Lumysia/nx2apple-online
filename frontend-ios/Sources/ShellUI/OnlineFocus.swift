import SwiftUI

@MainActor final class OnlineFocusScopes {
    private struct Scope {
        let owner: UUID
        let fallback: String
        let back: () -> Void
        var targets: [FocusTarget] = []
    }

    private var stack: [Scope] = []

    var isOpen: Bool { !stack.isEmpty }
    var targets: [FocusTarget] { stack.last?.targets ?? [] }
    var fallback: String? { stack.last?.fallback }

    func open(_ owner: UUID, fallback: String, back: @escaping () -> Void) {
        if let index = stack.firstIndex(where: { $0.owner == owner }) {
            stack[index] = Scope(owner: owner, fallback: fallback, back: back, targets: stack[index].targets)
        } else {
            stack.append(Scope(owner: owner, fallback: fallback, back: back))
        }
    }

    func update(_ owner: UUID, targets: [FocusTarget]) {
        guard let index = stack.firstIndex(where: { $0.owner == owner }) else { return }
        stack[index].targets = targets
    }

    func close(_ owner: UUID) { stack.removeAll { $0.owner == owner } }

    @discardableResult
    func back() -> Bool {
        guard let top = stack.last else { return false }
        top.back()
        return true
    }
}

struct OnlineFocusLink {
    let scopes: OnlineFocusScopes
    let handle: (ShellInput.Action) -> Void
}

private struct OnlineFocusKey: EnvironmentKey {
    static var defaultValue: OnlineFocusLink? { nil }
}

private struct CloseOnlineSheetKey: EnvironmentKey {
    static var defaultValue: @MainActor () -> Void { {} }
}

extension EnvironmentValues {
    var onlineFocus: OnlineFocusLink? {
        get { self[OnlineFocusKey.self] }
        set { self[OnlineFocusKey.self] = newValue }
    }

    var closeOnlineSheet: @MainActor () -> Void {
        get { self[CloseOnlineSheetKey.self] }
        set { self[CloseOnlineSheetKey.self] = newValue }
    }
}

struct OnlineFocusScope: ViewModifier {
    let fallback: String
    var back: (() -> Void)?

    @Environment(\.onlineFocus) private var link
    @Environment(\.shellFocus) private var focus
    @Environment(\.dismiss) private var dismiss
    @State private var owner = UUID()
    @State private var seen = FocusTargetBuffer()

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .onPreferenceChange(FocusTargets.self) { all in
                    seen.values = all.filter { $0.frame.width > 1 }
                    link?.scopes.update(owner, targets: seen.values)
                }
                .onAppear {
                    link?.scopes.open(owner, fallback: fallback, back: back ?? { dismiss() })
                    link?.scopes.update(owner, targets: seen.values)
                }
                .onDisappear { link?.scopes.close(owner) }
                .onChange(of: focus.id) { _, id in
                    guard focus.visible, let id, id.hasPrefix(FocusLayer.online.prefix) else { return }
                    proxy.scrollTo(id)
                }
                .modifier(ShellKeyboardNavigation(active: link != nil) { link?.handle($0) })
                .environment(\.closeOnlineSheet, close)
        }
    }

    private func close() {
        link?.scopes.close(owner)
        dismiss()
    }
}

extension View {
    func onlineFocus(_ fallback: String, back: (() -> Void)? = nil) -> some View {
        modifier(OnlineFocusScope(fallback: fallback, back: back))
    }
}
