import BurrowModel
import OnlineKit
import SwiftUI

struct OnlineMyProfileView: View {
    let players: [ShellPlayerProfile]
    let activeSlot: Int
    var onSelect: (Int) -> Void
    var onEdit: (String) -> Void
    var onAdd: () -> Void
    var onRemove: (Int) -> Void
    @ObservedObject var friends: OnlineFriends
    @ObservedObject var presence: OnlinePresenceFeed
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var profiles = OnlineProfiles.shared
    @Environment(\.dismiss) private var dismiss
    @State private var nameDraft = ""
    @State private var renaming = false
    @State private var choosingAvatar = false
    @State private var removing: ShellPlayerProfile?

    init(players: [ShellPlayerProfile], activeSlot: Int, onSelect: @escaping (Int) -> Void, onEdit: @escaping (String) -> Void,
         onAdd: @escaping () -> Void, onRemove: @escaping (Int) -> Void = { _ in },
         friends: OnlineFriends = .shared, presence: OnlinePresenceFeed = .shared) {
        self.players = players
        self.activeSlot = activeSlot
        self.onSelect = onSelect
        self.onEdit = onEdit
        self.onAdd = onAdd
        self.onRemove = onRemove
        self.friends = friends
        self.presence = presence
        p2p = friends.p2p
    }

    private var activeID: String { (players.first { $0.slot == activeSlot } ?? players.first)?.id ?? ShellPlayerProfile.defaultID }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(MyProfilePart.allCases, id: \.self) { section($0) }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("My profile"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }
                        .accessibilityIdentifier("profile.done")
                        .shellTarget("onl.profile.done", radius: ShellFocusTarget.capsule) { dismiss() }
                }
            }
            .refreshable { await friends.reload() }
            .task { await friends.reload() }
        }
        .onlineSheet("onl.profile.done")
        .presentationSizing(.form)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func section(_ part: MyProfilePart) -> some View {
        switch part {
        case .players:
            profilesSection
        case .recoveryPhrase:
            if p2p.ready, let phrase = p2p.recoveryPhrase { RecoveryPhraseSection(p2p: p2p, phrase: phrase) }
        case .player:
            if p2p.ready {
                playerCard
                visibilitySection
            } else {
                profileCard
                PlayerGateSections(friends: friends, showsFace: false)
            }
        case .blocked:
            if p2p.ready, !friends.blocked.isEmpty {
                Section {
                    NavigationLink {
                        BlockedPlayersView(friends: friends)
                    } label: {
                        SettingsLinkRow(title: ShellStrings.text("Blocked players"), symbol: "nosign", value: String(friends.blocked.count))
                    }
                    .accessibilityIdentifier("profile.blocked")
                }
            }
        case .thisDevice:
            if p2p.ready {
                DevicesSection(p2p: p2p)
                ForgetIdentitySection(friends: friends)
            }
        case .onlineSettings:
            OnlineSettingsSection()
        }
    }

    private var playerCard: some View {
        Section {
            VStack(spacing: 10) {
                Button { choosingAvatar = true } label: {
                    MyPicture(size: 104, status: myStatus)
                        .overlay(alignment: .bottomLeading) {
                            Image(systemName: "pencil.circle.fill").font(.system(size: 28)).symbolRenderingMode(.palette)
                                .foregroundStyle(.black, ShellPalette.cream)
                        }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(ShellStrings.text("Change avatar"))
                .accessibilityIdentifier("profile.avatar")
                .shellTarget("onl.profile.avatar", radius: ShellFocusTarget.capsule) { choosingAvatar = true }
                .sheet(isPresented: $choosingAvatar) { AvatarChooserView() }
                if renaming {
                    nameField
                } else {
                    Button { nameDraft = p2p.name; renaming = true } label: {
                        HStack(spacing: 6) {
                            Text(friends.me?.displayName ?? "").font(.title2.weight(.bold))
                            Image(systemName: "pencil").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.borderless).foregroundStyle(.primary)
                    .accessibilityIdentifier("profile.rename")
                    .shellTarget("onl.profile.rename") { nameDraft = p2p.name; renaming = true }
                }
                if let code = friends.me?.friendCode {
                    Text(verbatim: "\(ShellStrings.text("Friend code")) \(code)").font(.footnote.monospaced()).foregroundStyle(.secondary)
                        .lineLimit(1)
                        .onTapGesture { copyCode(code) }
                    CopyButton(id: "profile.copyCode", title: ShellStrings.text("Copy code"), copiedTitle: ShellStrings.text("Copied")) {
                        copyCode(code)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .buttonBorderShape(.capsule)
                    .accessibilityIdentifier("profile.copyCode")
                    .shellTarget("onl.profile.copyCode", radius: ShellFocusTarget.capsule) { copyCode(code) }
                }
                if let invite = URL(string: friends.invite), !friends.invite.isEmpty {
                    ShareLink(item: invite) {
                        Label(ShellStrings.text("Share invite link"), systemImage: "square.and.arrow.up").padding(.horizontal, 8)
                    }
                    .onlinePrimaryButton()
                    .controlSize(.large)
                    .buttonBorderShape(.capsule)
                    .padding(.top, 4)
                    .accessibilityIdentifier("profile.share")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    private func copyCode(_ code: String) {
        #if os(iOS)
        UIPasteboard.general.string = code
        #endif
        CopyFeedback.shared.flash("profile.copyCode")
    }

    private var myStatus: Person.Status {
        presence.visibility == .offline ? .offline : friends.me?.status == .active ? .active : .online
    }

    private var nameField: some View {
        let draft = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let changed = !draft.isEmpty && draft != p2p.name
        return HStack(spacing: 8) {
            TextField(ShellStrings.text("Your name"), text: $nameDraft)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .submitLabel(.done)
                .onSubmit(saveName)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier("profile.name")
            if changed {
                Button(ShellStrings.text("Save"), action: saveName)
                    .buttonStyle(.bordered).controlSize(.small)
                    .accessibilityIdentifier("profile.name.keep")
                    .shellTarget("onl.profile.name.keep", radius: ShellFocusTarget.capsule, action: saveName)
            }
        }
    }

    private func saveName() {
        let draft = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = false
        guard !draft.isEmpty, draft != p2p.name else { return }
        Task { await p2p.setName(draft) }
    }

    private var profileCard: some View {
        Section {
            VStack(spacing: 10) {
                profiles.face(profiles.current, size: 104)
                Text(name(players.first { $0.id == activeID })).font(.title2.weight(.bold)).lineLimit(1)
                ProfileBadge(online: profiles.isOnline(profiles.current))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    private var visibilitySection: some View {
        Section {
            Picker(ShellStrings.text("What friends see"), selection: $presence.visibility) {
                Text(ShellStrings.text("My game")).tag(OnlinePresenceFeed.Visibility.playing)
                Text(ShellStrings.text("Online only")).tag(OnlinePresenceFeed.Visibility.online)
                Text(ShellStrings.text("Appear offline")).tag(OnlinePresenceFeed.Visibility.offline)
            }
            .pickerStyle(.menu)
            .tint(ShellPalette.cream)
            .accessibilityIdentifier("profile.status")
        } footer: {
            Text(visibilityNote)
        }
    }

    private var visibilityNote: String {
        switch presence.visibility {
        case .playing: ShellStrings.text("While you play, friends see the game, with the app's name.")
        case .online: ShellStrings.text("While you play, friends see you online but not the game.")
        case .offline: ShellStrings.text("Friends see you offline.")
        }
    }

    private var profilesSection: some View {
        Section {
            ForEach(players) { profile in
                let current = profile.id == activeID
                Button { select(profile) } label: {
                    HStack(spacing: 12) {
                        profiles.face(profile.id, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name(profile)).foregroundStyle(.primary).lineLimit(1)
                            Text(profiles.isOnline(profile.id) ? ShellStrings.text("Plays online") : ShellStrings.text("Plays offline"))
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        if current { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(ShellPalette.cream) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(current ? .isSelected : [])
                .contextMenu {
                    Button { onEdit(profile.id) } label: { Label(ShellStrings.text("Edit profile"), systemImage: "pencil") }
                    if canRemove(profile) {
                        Button(role: .destructive) { removing = profile } label: { Label(ShellStrings.text("Remove profile"), systemImage: "trash") }
                    }
                }
                .accessibilityIdentifier("profile.switch.\(profile.slot)")
                .shellTarget("onl.profile.switch.\(profile.slot)") { select(profile) }
            }
            Button { onEdit(activeID) } label: {
                Label(ShellStrings.text("Edit profile"), systemImage: "pencil").labelStyle(SettingsRowLabelStyle())
            }
            .accessibilityIdentifier("profile.edit")
            .shellTarget("onl.profile.edit") { onEdit(activeID) }
            Button(action: onAdd) {
                Label(ShellStrings.text("Add profile"), systemImage: "person.badge.plus").labelStyle(SettingsRowLabelStyle())
            }
            .disabled(players.count >= ShellPlayerValidation.maxUsers)
            .accessibilityIdentifier("profile.add")
            .shellTarget("onl.profile.add", enabled: players.count < ShellPlayerValidation.maxUsers, action: onAdd)
            ProfileAskToggle()
        } header: {
            Text(ShellStrings.text("Profiles"))
        } footer: {
            Text(ShellStrings.text("Each player keeps separate saves and cloud sync. Games with an in-game user picker see all players together.")
                 + " " + ShellStrings.text("Up to 8 players are supported."))
        }
        .confirmationDialog(ShellStrings.text("Remove \(removing.map { name($0) } ?? "")?"),
                            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            if let profile = removing {
                Button(ShellStrings.text("Remove"), role: .destructive) {
                    removing = nil
                    onRemove(profile.slot)
                }
                .accessibilityIdentifier("profile.remove.confirm")
            }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        } message: {
            Text(removing.map { profiles.isOnline($0.id) } == true
                 ? ShellStrings.text("Their saves stay on this device, and their online player stays on their other devices.")
                 : ShellStrings.text("Their saves stay on this device and are not deleted."))
        }
    }

    private func canRemove(_ profile: ShellPlayerProfile) -> Bool { !profile.isDefault && players.count > 1 }

    private func select(_ profile: ShellPlayerProfile) {
        if profile.id != activeID { onSelect(profile.slot) }
    }

    private func name(_ profile: ShellPlayerProfile?) -> String { profiles.name(of: profile) }
}
