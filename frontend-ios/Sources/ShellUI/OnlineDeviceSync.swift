import OnlineKit
import SwiftUI

struct DeviceSyncCover: View {
    @ObservedObject var p2p: P2PFriends
    let close: () -> Void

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
            Button(action: goOn) {
                Text(sync == .unreachable ? ShellStrings.text("Continue") : ShellStrings.text("Continue without waiting"))
                    .frame(maxWidth: .infinity)
            }
            .onlinePrimaryButton()
            .controlSize(.large)
            .accessibilityIdentifier("sync.continue")
            .shellTarget("onl.sync.continue", radius: ShellFocusTarget.capsule, action: goOn)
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

    private func goOn() {
        p2p.continueWithoutWaiting()
        close()
    }
}

private struct DeviceSyncPrompt: ViewModifier {
    @ObservedObject var p2p: P2PFriends
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .onChange(of: p2p.deviceSync != nil, initial: true) { _, syncing in showing = syncing }
            #if os(iOS)
            .fullScreenCover(isPresented: $showing) { DeviceSyncCover(p2p: p2p) { showing = false } }
            #else
            .sheet(isPresented: $showing) { DeviceSyncCover(p2p: p2p) { showing = false } }
            #endif
    }
}

extension View {
    func showsDeviceSync(_ p2p: P2PFriends) -> some View {
        modifier(DeviceSyncPrompt(p2p: p2p))
    }
}
