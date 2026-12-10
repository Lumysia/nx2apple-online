import OnlineKit
import SwiftUI

/// Content-level actions: the parent decides whether this row is inline or in its bottom safe-area inset.
struct GameLaunchActions: View {
    let game: GameTile
    let primary: () -> Void
    var settings: (() -> Void)? = nil
    var focusPrefix = "lib."
    var expands = false
    var alignment: Alignment = .leading
    var transitionDuration: Double = 0.3
    @ObservedObject private var heat = DeviceHeat.shared
    @State private var divisionInsets = EdgeInsets()
    /// Supplied when the parent coordinates actions across its adaptive layouts.
    var glassNamespace: Namespace.ID? = nil
    @Namespace private var localGlassNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: alignment.horizontal, spacing: 10) {
            if let glassNamespace {
                buttons(in: glassNamespace)
            } else {
                GlassEffectContainer(spacing: 12) { buttons(in: localGlassNamespace) }
            }
            if heat.hot && playsOnline {
                Label(ShellStrings.text("This device is hot: the game may run slower and with simpler graphics."), systemImage: "thermometer.high")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("state.hot")
            }
        }
        .animation(reduceMotion ? nil : .smooth(duration: transitionDuration), value: game.state.actionTitle)
        .font(.headline)
        .padding(divisionInsets)
        .frame(maxWidth: .infinity, alignment: alignment)
        .onGeometryChange(for: EdgeInsets.self) { geometry in
            if #available(iOS 27.1, macOS 27.1, *) {
                return Self.insets(size: geometry.size, division: geometry.reservedRegions(kind: .division).first?.frame)
            }
            return EdgeInsets()
        } action: { divisionInsets = $0 }
    }
    @State private var choosingRoom = false
    @ObservedObject private var p2p = P2PFriends.shared

    private var playsOnline: Bool { Self.playsOnline(game.state) }

    static func playsOnline(_ state: GameState) -> Bool {
        if case .playable = state { return true }
        return false
    }

    private func launch() {
        if playsOnline { choosingRoom = true } else { primary() }
    }

    private func buttons(in namespace: Namespace.ID) -> some View {
        let joining = game.state.isJoining
        return HStack(spacing: 12) {
            Button(action: launch) {
                Label(OnlinePlayStart.title(game, p2p: p2p), systemImage: game.state.actionSymbol)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .contentTransition(.opacity)
                    .padding(.horizontal, expands ? 0 : 14)
                    .frame(maxWidth: expands ? .infinity : nil, minHeight: 26)
                    .foregroundStyle(.black)
            }
            .buttonStyle(.glassProminent)
            .tint(ShellPalette.cream)
            .controlSize(.large)
            .disabled(joining)
            .glassEffectID("primary", in: namespace)
            .glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)
            .accessibilityLabel(OnlinePlayStart.title(game, p2p: p2p) + ", " + game.title)
            .accessibilityIdentifier("state.action")
            .shellTarget(focusPrefix + "play", enabled: !joining, radius: ShellFocusTarget.capsule, action: launch)
            .sheet(isPresented: $choosingRoom) { PlaySheet(titleID: game.id, name: game.title, version: game.version, play: primary) }
            if playsOnline {
                PlayOfflineButton(titleID: game.id, name: game.title, play: primary, focusPrefix: focusPrefix)
                    .glassEffectID("offline", in: namespace)
                    .glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)
            }
            if let settings {
                Button(action: settings) {
                    Label(ShellStrings.text("Game settings"), systemImage: "slider.horizontal.3")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 26, minHeight: 26)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .frame(minWidth: 44, minHeight: 44)
                .glassEffectID("settings", in: namespace)
                .glassEffectTransition(reduceMotion ? .identity : .matchedGeometry)
                .accessibilityLabel(ShellStrings.text("Game settings") + ", " + game.title)
                .accessibilityIdentifier("settings.open")
                .shellTarget(focusPrefix + "settings", radius: ShellFocusTarget.capsule, action: settings)
            }
        }
    }

    // Keep the related actions together when a system division crosses their content column.
    nonisolated static func insets(size: CGSize, division: CGRect?) -> EdgeInsets {
        guard let division, division.intersects(CGRect(origin: .zero, size: size)), division.height > division.width else { return EdgeInsets() }
        let leading = max(0, division.minX), trailing = max(0, size.width - division.maxX)
        return leading >= trailing ? EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: size.width - leading) : EdgeInsets(top: 0, leading: size.width - trailing, bottom: 0, trailing: 0)
    }
}
