import SwiftUI
import AppKit
import NXCore
import NXLauncher
import NXModel
import OnlineKit

package struct FriendsTabBadge: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var seen = RoomChatSeen.shared

    @MainActor package init(friends: OnlineFriends = .shared) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
    }

    package var body: some View {
        ZStack { CountBadge(count: p2p.attentionCount(seen)) }
        .task {
            guard NSClassFromString("XCTestCase") == nil else { return }
            await friends.p2p.open()
        }
    }
}

struct CountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 9 ? "9+" : String(count))
                .font(DS.Font.footnote.weight(.bold)).monospacedDigit()
                .foregroundStyle(DS.Color.statusErrorOn)
                .padding(.horizontal, 5).frame(minWidth: 16, minHeight: 16)
                .background(DS.Color.statusErrorFill, in: Capsule())
                .accessibilityLabel(String(count))
        }
    }
}
