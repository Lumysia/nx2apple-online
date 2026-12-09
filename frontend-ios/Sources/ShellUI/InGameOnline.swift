#if os(iOS)
import BurrowModel
import Combine
import GameController
import OnlineKit
import SwiftUI
import UIKit

@MainActor public final class InGameOnline: ObservableObject {
    public static let shared = InGameOnline()

    public var setGameInput: (Bool) -> Void = { _ in }

    @Published var focus = FocusAppearance()
    let scopes = OnlineFocusScopes()
    private(set) var panelOpen = false
    private(set) var gameRunning = false

    private let friends: OnlineFriends
    private var window: InGameWindow?
    private var keyBefore: UIWindow?
    private var watching: Set<AnyCancellable> = []
    private var seen: [String: String] = [:]
    private var homeTimer: Timer?
    private var homeDown: Date?
    private var lastRoomLine: Int?

    init(friends: OnlineFriends = .shared) { self.friends = friends }

    public var inGame: Bool { window != nil }

    public func gameDidStart() {
        gameRunning = true
        guard window == nil, let scene = Self.activeScene() else { return }
        let window = InGameWindow(windowScene: scene, owner: self)
        window.windowLevel = .normal + 1
        window.isHidden = false
        self.window = window
        seen = Self.lastMessages(friends.p2p.chatList)
        let p2p = friends.p2p
        p2p.$chatList.receive(on: RunLoop.main).sink { [weak self] list in MainActor.assumeIsolated { self?.chatsChanged(list) } }.store(in: &watching)
        let seenRooms = RoomChatSeen.shared
        p2p.$chatList.combineLatest(p2p.$room, seenRooms.$seen, p2p.$list)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _, _ in
                MainActor.assumeIsolated {
                    let count = p2p.attentionCount(seenRooms)
                    if self?.window?.overlay.unread != count { self?.window?.overlay.unread = count }
                }
            }
            .store(in: &watching)
        lastRoomLine = p2p.room?.lines.last?.id
        p2p.$room.receive(on: RunLoop.main).sink { [weak self] room in MainActor.assumeIsolated { self?.roomChanged(room) } }.store(in: &watching)
        p2p.$gameToRestartInRoom.receive(on: RunLoop.main).sink { [weak self] title in MainActor.assumeIsolated { self?.restartAsked(title) } }
            .store(in: &watching)
        homeTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.readHome() }
        }
    }

    public func gameDidEnd() {
        homeTimer?.invalidate()
        homeTimer = nil
        watching.removeAll()
        if panelOpen { closePanel() }
        gameRunning = false
        window?.isHidden = true
        window = nil
    }

    public func take(_ action: ShellInput.Action) -> Bool {
        guard panelOpen else { return false }
        handle(action)
        return true
    }

    func togglePanel() {
        if panelOpen { closePanel() } else { openPanel(route: nil) }
    }

    func openPanel(route: FriendsRoute?) {
        guard let window, !panelOpen, let root = window.rootViewController else { return }
        setPanel(open: true)
        window.overlay.hideToast()
        keyBefore = Self.activeScene()?.windows.first { $0.isKeyWindow && $0 !== window }
        window.makeKey()
        focus = FocusAppearance(id: nil, visible: GCController.controllers().contains { $0.extendedGamepad != nil })
        let panel = UIHostingController(rootView: InGameFriendsPanel(model: self, friends: friends, route: route))
        panel.view.backgroundColor = .clear
        panel.overrideUserInterfaceStyle = .dark
        panel.modalPresentationStyle = .formSheet
        root.present(panel, animated: true)
    }

    func closePanel() {
        guard panelOpen else { return }
        window?.rootViewController?.presentedViewController?.dismiss(animated: true)
        panelDidClose()
    }

    func panelDidClose() {
        guard panelOpen else { return }
        setPanel(open: false)
        focus = FocusAppearance()
        keyBefore?.makeKey()
        keyBefore = nil
    }

    func handle(_ action: ShellInput.Action) {
        let targets = scopes.targets
        focus.visible = true
        if focus.id == nil || !targets.contains(where: { $0.id == focus.id }) {
            focus.id = scopes.fallback
            if action != .activate && action != .back { return }
        }
        switch action {
        case .activate: targets.first { $0.id == focus.id }?.activate()
        case .back: if !scopes.back() { closePanel() }
        case .left, .right, .up, .down: focus.id = FocusNavigation.next(from: focus.id, action: action, targets: targets) ?? focus.id
        case .settings, .controllers, .shellSettings: break
        }
    }

    func setPanel(open: Bool) {
        panelOpen = open
        guard gameRunning else { return }
        setGameInput(!open)
    }

    private func readHome() {
        let held = GCController.controllers().contains { $0.physicalInputProfile.buttons[GCInputButtonHome]?.isPressed == true }
        if held {
            if homeDown == nil { homeDown = Date() }
        } else if let down = homeDown {
            homeDown = nil
            if Date().timeIntervalSince(down) < 0.6 { togglePanel() }
        }
    }

    private func chatsChanged(_ list: [ChatConversation]) {
        let latest = Self.lastMessages(list)
        defer { seen = latest }
        guard !panelOpen else { return }
        for chat in list where !chat.muted && chat.unread > 0 {
            guard let message = chat.last, !message.mine, !message.retracted, seen[chat.person] != message.id else { continue }
            window?.overlay.showToast(title: title(of: chat, author: message.author), text: Self.preview(message)) { [weak self] in
                self?.openPanel(route: .conversation(chat.person))
            }
            return
        }
    }

    private func roomChanged(_ room: OnlineRoom?) {
        let last = room?.lines.last
        defer { lastRoomLine = last?.id }
        guard !panelOpen, let room, let line = last, line.id != lastRoomLine, line.slot != room.me?.slot else { return }
        window?.overlay.showToast(title: ShellStrings.text("Room chat"), text: RoomChatPreview.text(room)) { [weak self] in
            self?.openPanel(route: .room)
        }
    }

    private func restartAsked(_ title: String?) {
        guard title != nil, !panelOpen else { return }
        window?.overlay.showToast(title: ShellStrings.text("This game was started offline"),
                                  text: ShellStrings.text("Save in the game, then restart it in the room?")) { [weak self] in
            self?.openPanel(route: .room)
        }
    }

    private func title(of chat: ChatConversation, author: String) -> String {
        let sender = friends.person(author)?.displayName ?? ShellStrings.text("Someone")
        guard let group = friends.p2p.groups.first(where: { $0.conversation == chat.person }) else { return sender }
        return "\(sender) · \(group.name)"
    }

    private static func preview(_ message: ChatMessage) -> String {
        let text = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? ShellStrings.text("File") : text
    }

    private static func lastMessages(_ list: [ChatConversation]) -> [String: String] {
        Dictionary(list.compactMap { chat in chat.last.map { (chat.person, $0.id) } }, uniquingKeysWith: { a, _ in a })
    }

    private static func activeScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }
}

final class InGameWindow: UIWindow {
    let overlay: InGameOverlayController

    init(windowScene: UIWindowScene, owner: InGameOnline) {
        overlay = InGameOverlayController(owner: owner)
        super.init(windowScene: windowScene)
        backgroundColor = .clear
        rootViewController = overlay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === overlay.view ? nil : hit
    }
}

final class InGameOverlayController: UIViewController {
    private weak var owner: InGameOnline?
    private let button = UIButton(type: .custom)
    private let badge = UILabel()
    private let toast = UIControl()
    private let toastTitle = UILabel()
    private let toastText = UILabel()
    private var toastAction: (() -> Void)?
    private var dimTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private static let edgeKey = "ingame.friends.edge", heightKey = "ingame.friends.height"
    private static let size: CGFloat = 48

    var unread = 0 {
        didSet {
            badge.text = unread > 9 ? "9+" : String(unread)
            badge.isHidden = unread == 0
            if unread > oldValue { wake() }
        }
    }

    init(owner: InGameOnline) {
        self.owner = owner
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let glyph = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        button.setImage(UIImage(systemName: "person.2.fill", withConfiguration: glyph), for: .normal)
        button.tintColor = .white
        button.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        button.layer.cornerRadius = Self.size / 2
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        button.layer.borderWidth = 1
        button.accessibilityLabel = ShellStrings.text("Friends")
        button.accessibilityIdentifier = "ingame.friends"
        button.addAction(UIAction { [weak self] _ in self?.owner?.togglePanel() }, for: .touchUpInside)
        button.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
        view.addSubview(button)

        badge.font = .systemFont(ofSize: 11, weight: .bold)
        badge.textColor = .white
        badge.textAlignment = .center
        badge.backgroundColor = .systemRed
        badge.layer.cornerRadius = 9
        badge.layer.masksToBounds = true
        badge.isHidden = true
        button.addSubview(badge)

        toast.backgroundColor = UIColor.black.withAlphaComponent(0.78)
        toast.layer.cornerRadius = 16
        toast.alpha = 0
        toast.isHidden = true
        toast.accessibilityIdentifier = "ingame.toast"
        toast.isAccessibilityElement = true
        toast.addAction(UIAction { [weak self] _ in
            let action = self?.toastAction
            self?.hideToast()
            action?()
        }, for: .touchUpInside)
        toastTitle.font = .systemFont(ofSize: 13, weight: .semibold)
        toastTitle.textColor = .white
        toastText.font = .systemFont(ofSize: 13)
        toastText.textColor = UIColor.white.withAlphaComponent(0.85)
        for label in [toastTitle, toastText] {
            label.lineBreakMode = .byTruncatingTail
            label.isUserInteractionEnabled = false
            toast.addSubview(label)
        }
        view.addSubview(toast)
        wake()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        placeButton()
        let width = min(view.bounds.width - 32, 360)
        toast.frame = CGRect(x: (view.bounds.width - width) / 2, y: view.safeAreaInsets.top + 12, width: width, height: 54)
        toastTitle.frame = CGRect(x: 14, y: 8, width: width - 28, height: 18)
        toastText.frame = CGRect(x: 14, y: 27, width: width - 28, height: 18)
    }

    private func placeButton() {
        let defaults = UserDefaults.standard
        let right = defaults.object(forKey: Self.edgeKey) as? Bool ?? true
        let height = defaults.object(forKey: Self.heightKey) as? Double ?? 0.2
        let area = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 8, dy: 8)
        guard area.width > Self.size, area.height > Self.size else { return }
        let x = right ? area.maxX - Self.size : area.minX
        let y = area.minY + (area.height - Self.size) * height
        button.frame = CGRect(x: x, y: y, width: Self.size, height: Self.size)
        badge.frame = CGRect(x: Self.size - 16, y: -4, width: 20, height: 18)
    }

    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        wake()
        let move = pan.translation(in: view)
        pan.setTranslation(.zero, in: view)
        button.center = CGPoint(x: button.center.x + move.x, y: button.center.y + move.y)
        guard pan.state == .ended || pan.state == .cancelled else { return }
        let area = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 8, dy: 8)
        let height = (button.frame.minY - area.minY) / max(area.height - Self.size, 1)
        UserDefaults.standard.set(button.center.x > view.bounds.midX, forKey: Self.edgeKey)
        UserDefaults.standard.set(Double(min(max(height, 0), 1)), forKey: Self.heightKey)
        UIView.animate(withDuration: 0.2) { self.placeButton() }
    }

    private func wake() {
        button.alpha = 1
        dimTask?.cancel()
        dimTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            UIView.animate(withDuration: 0.4) { self?.button.alpha = 0.3 }
        }
    }

    func showToast(title: String, text: String, open: @escaping () -> Void) {
        toastTitle.text = title
        toastText.text = text
        toast.accessibilityLabel = "\(title), \(text)"
        toastAction = open
        toast.isHidden = false
        UIView.animate(withDuration: 0.2) { self.toast.alpha = 1 }
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.hideToast()
        }
    }

    func hideToast() {
        toastTask?.cancel()
        toastAction = nil
        UIView.animate(withDuration: 0.2, animations: { self.toast.alpha = 0 }) { _ in
            if self.toast.alpha == 0 { self.toast.isHidden = true }
        }
    }
}

struct InGameFriendsPanel: View {
    @ObservedObject var model: InGameOnline
    let friends: OnlineFriends
    let route: FriendsRoute?

    var body: some View {
        OnlineFriendsView(friends: friends, route: route)
            .environment(\.onlineFocus, OnlineFocusLink(scopes: model.scopes, handle: { model.handle($0) }))
            .environment(\.shellFocus, model.focus)
            .onDisappear { model.panelDidClose() }
    }
}
#endif
