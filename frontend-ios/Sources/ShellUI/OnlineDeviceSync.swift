import OnlineKit
import SwiftUI

struct DeviceSyncCover: View {
    @ObservedObject var p2p: P2PFriends

    var body: some View {
        let sync = p2p.deviceSync ?? .waiting(messages: 0, chats: 0)
        VStack(spacing: 20) {
            Spacer()
            icon(sync)
            Text(sync == .unreachable ? ShellStrings.text("Your other devices aren’t reachable") : ShellStrings.text("Syncing from your other devices"))
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            detail(sync)
            Spacer()
            DeviceSyncContinue(p2p: p2p, unreachable: sync == .unreachable)
        }
        .padding(32)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ShellPalette.background)
        .onlineSheet("onl.sync.continue", back: {})
        .interactiveDismissDisabled()
    }

    @ViewBuilder private func icon(_ sync: DeviceSync) -> some View {
        if sync == .unreachable {
            Image(systemName: "wifi.exclamationmark").font(.system(size: 56)).foregroundStyle(.secondary)
        } else {
            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 56)).foregroundStyle(ShellPalette.cream)
                .symbolEffect(.rotate, options: .repeating)
        }
    }

    @ViewBuilder private func detail(_ sync: DeviceSync) -> some View {
        switch sync {
        case .waiting(let messages, let chats):
            ProgressView()
            Text(ShellStrings.text("\(messages.formatted()) messages in \(chats.formatted()) chats so far"))
                .foregroundStyle(.secondary).monospacedDigit()
        case .syncing(let received, let expected, let fraction):
            ProgressView(value: fraction).tint(ShellPalette.cream)
            Text(ShellStrings.text("\(received.formatted()) of \(expected.formatted()) messages"))
                .foregroundStyle(.secondary).monospacedDigit()
        case .unreachable:
            Text(ShellStrings.text("Your chats arrive as soon as one of your other devices is online. You can start playing now."))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

}

private struct DeviceSyncContinue: View {
    @ObservedObject var p2p: P2PFriends
    let unreachable: Bool
    @Environment(\.closeOnlineSheet) private var close

    var body: some View {
        Button(action: goOn) {
            Text(unreachable ? ShellStrings.text("Continue") : ShellStrings.text("Continue without waiting"))
                .frame(maxWidth: .infinity)
        }
        .onlinePrimaryButton()
        .controlSize(.large)
        .accessibilityIdentifier("sync.continue")
        .shellTarget("onl.sync.continue", radius: ShellFocusTarget.capsule, action: goOn)
    }

    private func goOn() {
        p2p.continueWithoutWaiting()
        close()
    }
}

extension View {
    func showsDeviceSync(_ p2p: P2PFriends) -> some View {
        let syncing = Binding(get: { p2p.deviceSync != nil }, set: { if !$0 { p2p.continueWithoutWaiting() } })
        #if os(iOS)
        return fullScreenCover(isPresented: syncing) { DeviceSyncCover(p2p: p2p) }
        #else
        return sheet(isPresented: syncing) { DeviceSyncCover(p2p: p2p) }
        #endif
    }
}
