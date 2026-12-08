import OnlineKit
import SwiftUI

/// "Play together" next to Play on the main screen: opens the room controls (open a room, join one a friend or another of the
/// player's devices hosts, or paste a link). In a room for this game it shows the room and how many are in it.
struct PlayTogetherButton: View {
    let titleID: String
    let name: String
    var version = ""
    let play: () -> Void
    var focusPrefix = "lib."
    @ObservedObject private var p2p: P2PFriends = .shared
    @State private var open = false

    private var inRoom: OnlineRoom? { p2p.room.flatMap { $0.titleID == titleID.uppercased() ? $0 : nil } }
    private var offers: Int { inRoom == nil ? p2p.roomOffers(titleID: titleID).count : 0 }

    var body: some View {
        Button { open = true } label: {
            Label(label, systemImage: "shareplay")   // not person.2: that is Friends in the top bar
                .labelStyle(.iconOnly)
                .frame(minWidth: 26, minHeight: 26)
                .overlay(alignment: .topTrailing) {
                    if let count = badge {
                        Text(verbatim: "\(count)").font(.caption2.weight(.bold)).monospacedDigit()
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(ShellPalette.cream, in: Capsule()).foregroundStyle(.black)
                            .offset(x: 10, y: -8)
                    }
                }
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel(label + ", " + name)
        .accessibilityIdentifier("room.together")
        .shellTarget(focusPrefix + "together", radius: ShellFocusTarget.capsule) { open = true }
        .sheet(isPresented: $open) {
            NavigationStack {
                Form {
                    Section { RoomControls(titleID: titleID, name: name, version: LobbyVersion.usable(version), play: { open = false; play() }) } footer: { RoomFooter(titleID: titleID) }
                    if inRoom == nil { LobbySection(p2p: p2p, titleID: titleID, name: name, version: LobbyVersion.usable(version), play: { open = false; play() }) }
                }
                    .navigationTitle(ShellStrings.text("Play together"))
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button(ShellStrings.text("Done")) { open = false } } }
            }
            .presentationDetents([.medium, .large])
        }
        .task { await p2p.open() }
    }

    private var label: String {
        guard let room = inRoom else { return ShellStrings.text("Play together") }
        return room.hosting ? ShellStrings.text("Your room is open") : ShellStrings.text("You are in a room")
    }

    /// Players in the room with this one, or rooms waiting to be joined.
    private var badge: Int? {
        if let room = inRoom { return room.members.filter(\.connected).count + 1 }
        return offers > 0 ? offers : nil
    }
}
