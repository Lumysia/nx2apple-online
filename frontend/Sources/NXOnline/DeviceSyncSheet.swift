import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

/// The chats of the player's other devices arriving on this one just after linking it, with a real progress bar when known.
struct DeviceSyncSheet: View {
    @ObservedObject var p2p: P2PFriends
    let sync: DeviceSync
    @EnvironmentObject private var loc: Localizer
    @State private var turning = false

    var body: some View {
        VStack(spacing: DS.Space.l) {
            Image(systemName: sync == .unreachable ? "wifi.exclamationmark" : "arrow.triangle.2.circlepath")
                .font(.system(size: 44, weight: .light)).foregroundStyle(DS.Color.accent)
                .rotationEffect(.degrees(turning && sync != .unreachable ? 360 : 0))
                .animation(sync == .unreachable ? nil : .linear(duration: 1.6).repeatForever(autoreverses: false), value: turning)
                .onAppear { turning = true }
                .accessibilityHidden(true)
            Text(loc.t(sync == .unreachable ? "online.sync.unreachable" : "online.sync.title"))
                .font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary).multilineTextAlignment(.center)
            progress
            DSSheetPrimaryButton(loc.t(sync == .unreachable ? "online.sync.continue" : "online.sync.skip"), action: p2p.continueWithoutWaiting)
                .padTarget("devicesync.continue", scope: "devicesync", focusColor: DS.Color.accentOn, activate: p2p.continueWithoutWaiting)
        }
        .padding(DS.Space.xl)
        .frame(width: 420)
        .dsSheetSurface()
    }

    @ViewBuilder private var progress: some View {
        switch sync {
        case .waiting(let messages, let chats):
            ProgressView().controlSize(.small)
            Text(String(format: loc.t("online.sync.soFar"), String(messages), String(chats)))
                .font(DS.Font.callout).monospacedDigit().foregroundStyle(DS.Color.textSecondary)
        case .syncing(let received, let expected, let fraction):
            ProgressView(value: fraction).frame(maxWidth: .infinity)
            Text(String(format: loc.t("online.sync.count"), String(received), String(expected)))
                .font(DS.Font.callout).monospacedDigit().foregroundStyle(DS.Color.textSecondary)
        case .unreachable:
            Text(loc.t("online.sync.unreachableNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DeviceSyncPresenter: ViewModifier {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { p2p.deviceSync != nil }, set: { _ in })) {
                if let sync = p2p.deviceSync {
                    DeviceSyncSheet(p2p: p2p, sync: sync).environmentObject(loc).environmentObject(pad).interactiveDismissDisabled()
                }
            }
            .onChange(of: p2p.deviceSync == nil) { gone in pad.scope = gone ? "main" : "devicesync" }
    }
}
