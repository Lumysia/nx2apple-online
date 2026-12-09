import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct OpenRoomForm: View {
    @ObservedObject var p2p: P2PFriends
    let titleID: String
    let name: String
    let version: String?
    let cancel: () -> Void
    let opened: (OnlineRoom) -> Void
    @State var isPublic = false
    @EnvironmentObject private var loc: Localizer
    @State private var places = RoomPlaces.usual
    @State private var note = ""
    @State private var busy = false
    @State private var failed = false

    static let noteLimit = 120

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Picker(loc.t("online.rooms.open"), selection: $isPublic) {
                Text(loc.t("online.rooms.private")).tag(false)
                Text(loc.t("online.lobby.public")).tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            .padTarget("rooms.kind", scope: "main", adjust: { by in isPublic = by > 0 })
            if isPublic {
                if let version {
                    LobbyPlaces(places: $places)
                    Text(String(format: loc.t("online.lobby.note"), version)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    OnlineField(placeholder: loc.t("online.lobby.notePlaceholder"), text: $note, label: loc.t("online.lobby.noteLabel"), onSubmit: open)
                        .onChange(of: note) { value in if value.count > Self.noteLimit { note = String(value.prefix(Self.noteLimit)) } }
                } else {
                    Text(loc.t("online.lobby.noVersion")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(String(format: loc.t("online.rooms.hostNote"), name)).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if failed, case .friends(let reason) = p2p.notice {
                DSRowMessageView(.warning(reason))
            }
            HStack(spacing: DS.Space.s) {
                Button(loc.t("online.lobby.cancel"), action: cancel)
                    .padTarget("rooms.cancel", scope: "main", activate: cancel)
                Spacer(minLength: DS.Space.s)
                Button(action: open) {
                    LauncherHeroActionLabel(title: loc.t("online.lobby.openAndPlay"), symbol: isPublic ? "globe" : "person.2.fill", loading: busy)
                }
                .buttonStyle(LauncherActionButtonStyle())
                .disabled(!canOpen)
                .padTarget("rooms.host", scope: "main", enabled: canOpen, activate: open)
            }
        }
    }

    private var canOpen: Bool { !busy && !p2p.roomBusy && (!isPublic || version != nil) }

    private func open() {
        guard canOpen else { return }
        busy = true
        failed = false
        Task {
            let done = if isPublic, let version {
                await p2p.hostPublicRoom(titleID: titleID, version: version, game: name, places: places, note: note)
            } else {
                await p2p.hostRoom(titleID: titleID, game: name)
            }
            if done, let room = p2p.room {
                opened(room)
            } else {
                failed = true
            }
            busy = false
        }
    }
}

struct LobbyPlaces: View {
    @Binding var places: Int
    @EnvironmentObject private var loc: Localizer
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            HStack(spacing: DS.Space.s) {
                Text(loc.t("online.lobby.placesLabel")).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                Spacer(minLength: DS.Space.s)
                OnlineField(placeholder: String(places), text: $text, label: loc.t("online.lobby.placesLabel"), monospaced: true,
                            onSubmit: settle, onLeave: settle)
                    .frame(width: 56)
                Stepper(loc.t("online.lobby.placesLabel"), value: $places, in: RoomPlaces.range).labelsHidden()
                    .padTarget("rooms.places", scope: "main", adjust: { by in places = RoomPlaces.clamped(places + by) })
            }
            Text(loc.t("online.lobby.placesNote")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear(perform: settle)
        .onChange(of: text) { value in places = RoomPlaces.typed(value, current: places) }
        .onChange(of: places) { value in if RoomPlaces.typed(text, current: value) != value { text = String(value) } }
    }

    private func settle() { text = String(places) }
}
