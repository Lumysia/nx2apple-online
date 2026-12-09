import SwiftUI
import AppKit
import UniformTypeIdentifiers
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct ProfileSheet: View {
    @ObservedObject private var sync: ProfileSync
    @ObservedObject private var players: PlayerProfileStore
    @ObservedObject private var profiles: OnlineProfiles
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus

    static let scope = "profiles"
    private var scope: String { Self.scope }

    init(sync: ProfileSync, players: PlayerProfileStore) {
        _sync = ObservedObject(wrappedValue: sync)
        _players = ObservedObject(wrappedValue: players)
        _profiles = ObservedObject(wrappedValue: sync.profiles)
    }

    var body: some View {
        Group {
            switch sync.page {
            case .pick:
                pick
            case .new:
                ProfileEditor(sync: sync, players: players, editing: nil)
            case .edit(let id):
                if let profile = players.profiles.first(where: { $0.id == id }) {
                    ProfileEditor(sync: sync, players: players, editing: profile).id(id)
                } else {
                    pick
                }
            case .confirmRemove(let id):
                confirmRemove(id)
            }
        }
        .padScope(scope, pad)
        .onAppear { pad.scope = scope }
        .onExitCommand { sync.back() }
    }

    // MARK: Who's playing

    private var pick: some View {
        DSSheet(width: 640, title: loc.t("profiles.title")) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 160), spacing: DS.Space.m)], spacing: DS.Space.m) {
                ForEach(players.profiles) { profile in card(profile) }
                addCard
            }
            Text(loc.t("players.cloudNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            CardDivider()
            HStack(spacing: DS.Space.s) {
                VStack(alignment: .leading, spacing: DS.Space.xxs) {
                    Text(loc.t("profiles.askAtLaunch")).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                    Text(loc.t("profiles.askAtLaunchNote")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: DS.Space.s)
                Toggle(loc.t("profiles.askAtLaunch"), isOn: $profiles.askAtLaunch).labelsHidden().toggleStyle(LauncherSwitchStyle())
                    .padTarget("profiles.ask", scope: scope) { profiles.askAtLaunch.toggle() }
            }
        } buttons: {
            DSSheetPrimaryButton(loc.t("profiles.done")) { sync.back() }
                .padTarget("profiles.cancel", scope: scope, focusColor: DS.Color.accentOn) { sync.back() }
        }
        .onAppear { pad.focused = "profiles.card." + profiles.current }
    }

    private func openMine() {
        sync.switcherOpen = false
        OnlineNavigation.openMyProfile()
    }

    private func card(_ profile: PlayerProfile) -> some View {
        let current = profile.id == profiles.current
        let name = players.displayName(profile)
        let open = { if current { openMine() } else { sync.select(profile.id) } }
        return Button(action: open) {
            VStack(spacing: DS.Space.xs) {
                profiles.picture(of: profile.id, size: 76)
                    .padding(3)
                    .overlay(Circle().strokeBorder(current ? DS.Color.accent : .clear, lineWidth: 3))
                    .overlay(alignment: .topTrailing) {
                        if current {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 20, weight: .semibold))
                                .symbolRenderingMode(.palette).foregroundStyle(DS.Color.accentOn, DS.Color.accent)
                                .accessibilityHidden(true)
                        }
                    }
                Text(name).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary).lineLimit(1).truncationMode(.tail)
                badge(profile.id)
            }
            .padding(DS.Space.s)
            .frame(maxWidth: .infinity, minHeight: 156)
            .background(current ? DS.Color.surfaceRaised : DS.Color.surface, in: RoundedRectangle(cornerRadius: DS.Radius.card))
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.card))
        }
        .buttonStyle(.plain).launcherHover()
        .accessibilityLabel(name)
        .accessibilityValue(detail(profile))
        .accessibilityAddTraits(current ? .isSelected : [])
        .help(current ? loc.t("profile.title") : "")
        .contextMenu {
            Button(loc.t("profiles.edit")) { sync.page = .edit(profile.id) }
            if !profile.isDefault {
                Button(loc.t("profiles.removeButton"), role: .destructive) { sync.page = .confirmRemove(profile.id) }
            }
        }
        .padTarget("profiles.card." + profile.id, scope: scope, radius: DS.Radius.card, activate: open)
    }

    private func badge(_ id: String) -> some View {
        let online = profiles.isOnline(id)
        return Label(loc.t(online ? "profiles.badge.online" : "profiles.badge.local"), systemImage: online ? "globe" : "house")
            .labelStyle(.titleAndIcon)
            .font(DS.Font.footnote)
            .foregroundStyle(online ? DS.Color.statusSuccess : DS.Color.textSecondary)
            .lineLimit(1)
    }

    private var addCard: some View {
        let full = players.isFull
        return Button { sync.page = .new } label: {
            VStack(spacing: DS.Space.xs) {
                Image(systemName: "plus").font(.system(size: 28, weight: .semibold)).foregroundStyle(DS.Color.symbolDefault)
                    .frame(width: 82, height: 82)
                    .overlay(Circle().strokeBorder(DS.Color.separator, style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                Text(loc.t("profiles.add")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Text(full ? loc.t("profiles.full") : " ").font(DS.Font.footnote).foregroundStyle(DS.Color.textSecondary).lineLimit(1)
            }
            .padding(DS.Space.s)
            .frame(maxWidth: .infinity, minHeight: 156)
            .contentShape(RoundedRectangle(cornerRadius: DS.Radius.card))
        }
        .buttonStyle(.plain).launcherHover()
        .disabled(full)
        .opacity(full ? 0.5 : 1)
        .accessibilityLabel(loc.t("profiles.add"))
        .padTarget("profiles.add", scope: scope, radius: DS.Radius.card, enabled: !full) { if !full { sync.page = .new } }
    }

    private func detail(_ profile: PlayerProfile) -> String {
        var parts = [loc.t(profiles.isOnline(profile.id) ? "profiles.badge.online" : "profiles.badge.local")]
        if profile.id == profiles.current { parts.append(loc.t("profiles.playing")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Remove

    @ViewBuilder private func confirmRemove(_ id: String) -> some View {
        let name = players.profiles.first(where: { $0.id == id }).map { players.displayName($0) } ?? ""
        DSSheet(title: String(format: loc.t("profiles.removeAsk"), name),
                message: loc.t(profiles.isOnline(id) ? "profiles.removeNoteOnline" : "profiles.removeNote")) {
            EmptyView()
        } buttons: {
            DSSheetConfirmButtons(cancelTitle: loc.t("profiles.cancel"), confirmTitle: loc.t("profiles.remove"), role: .destructive,
                                  scope: scope, cancel: { sync.back() }, confirm: { sync.remove(id) })
        }
    }
}

struct ProfileEditor: View {
    @ObservedObject private var sync: ProfileSync
    @ObservedObject private var players: PlayerProfileStore
    private let editing: PlayerProfile?
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus
    @State private var name = ""
    @State private var animal = AvatarAnimals.names.randomElement() ?? "Otter"
    @State private var photo: Data?
    @State private var pictureChanged = false
    @State private var online = true
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private var scope: String { ProfileSheet.scope }
    private var profiles: OnlineProfiles { sync.profiles }

    init(sync: ProfileSync, players: PlayerProfileStore, editing: PlayerProfile?) {
        _sync = ObservedObject(wrappedValue: sync)
        _players = ObservedObject(wrappedValue: players)
        self.editing = editing
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { players.canUse(name: name, for: editing?.id) }
    private var problem: String? {
        guard !trimmed.isEmpty, !valid else { return nil }
        return AccountUsersRegistry.isValidNickname(trimmed) ? loc.t("profiles.nameTaken") : loc.t("players.nameInvalid")
    }
    private var colorKey: String { editing.map { profiles.lookKey($0.id) } ?? PlayerProfile.slug(for: trimmed, taken: Set(players.profiles.map(\.id))) }
    private var color: String { editing.map { profiles.color($0.id) } ?? AvatarAnimals.color(forKey: colorKey) }
    private var wasOnline: Bool { editing.map { profiles.isOnline($0.id) } ?? false }
    private var onlineMessage: DSRowMessage? {
        guard editing != nil else { return nil }
        if wasOnline && !online { return .warning(loc.t("profiles.goLocalNote")) }
        if !wasOnline && online { return .info(loc.t("profiles.goOnlineNote")) }
        return nil
    }

    var body: some View {
        DSSheet(width: 580, title: loc.t(editing == nil ? "profiles.newTitle" : "profiles.editTitle")) {
            HStack(alignment: .center, spacing: DS.Space.l) {
                ProfilePicture(image: photo.flatMap { NSImage(data: $0) }, animal: animal, color: color, size: 96)
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text(loc.t("profiles.name")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                    TextField(loc.t("profiles.namePlaceholder"), text: $name)
                        .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                        .padding(.horizontal, DS.Space.s).frame(height: DS.Control.height)
                        .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
                        .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(nameFocused ? DS.Color.accent : DS.Color.separator))
                        .focused($nameFocused)
                        .onSubmit(save)
                        .accessibilityLabel(loc.t("profiles.name"))
                        .padTarget("profiles.name", scope: scope, radius: DS.Radius.chip) { nameFocused = true }
                    if let problem {
                        Text(problem).font(DS.Font.callout).foregroundStyle(DS.Color.statusWarning).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            VStack(alignment: .leading, spacing: DS.Space.s) {
                Text(loc.t("profiles.picture")).font(DS.Font.headline).foregroundStyle(DS.Color.textPrimary)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(44), spacing: DS.Space.s), count: 6), alignment: .leading, spacing: DS.Space.s) {
                    ForEach(AvatarAnimals.names, id: \.self) { option in
                        let chosen = photo == nil && animal == option
                        Button { choose(option) } label: {
                            ProfilePicture(image: nil, animal: option, color: color, size: 40)
                                .padding(2)
                                .overlay(Circle().strokeBorder(chosen ? DS.Color.accent : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain).launcherHover()
                        .accessibilityLabel(option).accessibilityAddTraits(chosen ? .isSelected : [])
                        .padTarget("profiles.animal." + option, scope: scope) { choose(option) }
                    }
                }
                HStack(spacing: DS.Space.s) {
                    Button(loc.t(photo == nil ? "profiles.photo" : "profiles.photoChange"), action: choosePhoto)
                        .padTarget("profiles.photo", scope: scope, activate: choosePhoto)
                    if photo != nil {
                        Button(loc.t("profiles.photoRemove")) { choose(animal) }
                            .padTarget("profiles.photoRemove", scope: scope) { choose(animal) }
                    }
                }
                .buttonStyle(LauncherSecondaryButtonStyle())
            }
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                HStack(spacing: DS.Space.s) {
                    VStack(alignment: .leading, spacing: DS.Space.xxs) {
                        Text(loc.t("profiles.playOnline")).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                        Text(loc.t(online ? "profiles.playOnlineNote" : "profiles.playLocalNote")).font(DS.Font.callout)
                            .foregroundStyle(DS.Color.textSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: DS.Space.s)
                    Toggle(loc.t("profiles.playOnline"), isOn: $online).labelsHidden().toggleStyle(LauncherSwitchStyle())
                        .padTarget("profiles.online", scope: scope) { online.toggle() }
                }
                if let onlineMessage { DSRowMessageView(onlineMessage) }
            }
        } leading: {
            EmptyView()
        } buttons: {
            Button(loc.t("profiles.cancel")) { sync.back() }
                .buttonStyle(DSSecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padTarget("profiles.cancel", scope: scope) { sync.back() }
            DSSheetPrimaryButton(loc.t(editing == nil ? "profiles.create" : "profiles.save"), action: save)
                .disabled(!valid)
                .padTarget("profiles.save", scope: scope, focusColor: DS.Color.accentOn, enabled: valid, activate: save)
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let editing {
            name = players.displayName(editing)
            animal = profiles.animal(editing.id)
            photo = profiles.picture(editing.id).flatMap { try? Data(contentsOf: $0) }
            online = profiles.isOnline(editing.id)
        }
        nameFocused = editing == nil
        pad.focused = editing == nil ? "profiles.name" : "profiles.cancel"
    }

    private func choose(_ option: String) {
        animal = option
        if photo != nil { photo = nil }
        pictureChanged = true
    }

    private func choosePhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let picked = try? Data(contentsOf: url),
              let data = AvatarSquare.jpeg(picked, side: 512) else { return }
        photo = data
        pictureChanged = true
    }

    private func save() {
        guard valid else { return }
        guard let editing else {
            guard sync.create(name: name, online: online, animal: animal, photo: photo) else { return }
            sync.switcherOpen = false
            if online { NotificationCenter.default.post(name: .openFriendsTab, object: nil) }
            return
        }
        let joining = !wasOnline && online && editing.id == profiles.current
        sync.rename(editing.id, to: name)
        if pictureChanged { sync.profiles.choosePicture(editing.id, animal: animal, photo: photo) }
        sync.profiles.setOnline(editing.id, online)
        if joining {
            sync.switcherOpen = false
            NotificationCenter.default.post(name: .openFriendsTab, object: nil)
        } else {
            sync.back()
        }
    }
}
