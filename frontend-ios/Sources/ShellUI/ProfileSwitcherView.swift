import NextendoKit
import SwiftUI

struct ProfileSwitcherView: View {
    let players: [ShellPlayerProfile]
    let activeSlot: Int
    var onSelect: (Int) -> Void
    var onCreate: (String) -> Bool
    var onRename: (Int, String) -> Bool
    var onRemove: (Int) -> Void
    var onClose: () -> Void
    var onOpenFriends: () -> Void
    var onModalPresentedChange: ((Bool) -> Void)? = nil

    @ObservedObject private var model = ProfileSwitch.shared
    @ObservedObject private var profiles = OnlineProfiles.shared
    @Environment(\.shellFocus) private var focus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isFull: Bool { players.count >= ShellPlayerValidation.maxUsers }
    private var activeID: String { (players.first { $0.slot == activeSlot } ?? players.first)?.id ?? ShellPlayerProfile.defaultID }

    var body: some View {
        Group {
            switch model.page {
            case .pick:
                pick
            case .manage:
                manage
            case .new:
                editor(nil)
            case .edit(let id):
                if let profile = players.first(where: { $0.id == id }) {
                    editor(profile).id(id)
                } else {
                    manage
                }
            }
        }
        .tint(ShellPalette.cream)
        .preferredColorScheme(.dark)
        .accessibilityIdentifier("players.page")
        .onAppear { model.focusRequest = model.focus(for: model.page) }
    }

    private func editor(_ profile: ShellPlayerProfile?) -> some View {
        ProfileEditorView(players: players, editing: profile, onCreate: onCreate, onRename: onRename, onRemove: onRemove,
                          onClose: onClose, onOpenFriends: onOpenFriends, onModalPresentedChange: onModalPresentedChange)
    }

    private func name(_ profile: ShellPlayerProfile) -> String {
        profile.name.isEmpty ? ShellStrings.text("Player 1") : profile.name
    }

    private func select(_ profile: ShellPlayerProfile) {
        if profile.slot != activeSlot { onSelect(profile.slot) }
        onClose()
    }

    private var pick: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 136, maximum: 180), spacing: 14)], spacing: 14) {
                    ForEach(players) { card($0).id("ply.card." + $0.id) }
                    addCard.id("ply.add")
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                Button { model.go(.manage) } label: {
                    Label(ShellStrings.text("Manage"), systemImage: "slider.horizontal.3")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .accessibilityIdentifier("profiles.manage")
                .shellTarget("ply.manage", radius: ShellFocusTarget.capsule) { model.go(.manage) }
                .padding(.vertical, 24)
                .id("ply.manage")
            }
            .scrollContentBackground(.hidden)
            .background(ShellPalette.background)
            .onChange(of: focus.id) { _, id in scroll(proxy, to: id) }
        }
    }

    private func card(_ profile: ShellPlayerProfile) -> some View {
        let current = profile.id == activeID
        let title = name(profile)
        return Button { select(profile) } label: {
            VStack(spacing: 8) {
                profiles.face(profile.id, size: 84)
                    .padding(4)
                    .overlay(Circle().strokeBorder(current ? ShellPalette.cream : .clear, lineWidth: 3))
                    .overlay(alignment: .topTrailing) {
                        if current {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 22, weight: .semibold))
                                .symbolRenderingMode(.palette).foregroundStyle(.black, ShellPalette.cream)
                                .accessibilityHidden(true)
                        }
                    }
                Text(title).font(.headline).foregroundStyle(.primary).lineLimit(1).truncationMode(.tail)
                ProfileBadge(online: profiles.isOnline(profile.id))
            }
            .padding(.vertical, 16).padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 176)
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .glassEffect(current ? .regular.tint(ShellPalette.cream.opacity(0.14)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 24))
        .accessibilityLabel(title)
        .accessibilityValue(detail(profile))
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityIdentifier("profiles.card.\(profile.slot)")
        .shellTarget("ply.card." + profile.id, radius: 24) { select(profile) }
    }

    private var addCard: some View {
        Button { if !isFull { model.go(.new) } } label: {
            VStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 30, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: 92, height: 92)
                    .overlay(Circle().strokeBorder(.secondary.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
                Text(ShellStrings.text("Add profile")).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text(isFull ? ShellStrings.text("8 profiles at most") : " ").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 16).padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 176)
            .contentShape(RoundedRectangle(cornerRadius: 24))
        }
        .buttonStyle(.plain)
        .disabled(isFull)
        .opacity(isFull ? 0.5 : 1)
        .accessibilityLabel(ShellStrings.text("Add profile"))
        .accessibilityIdentifier("profiles.add")
        .shellTarget("ply.add", enabled: !isFull, radius: 24) { if !isFull { model.go(.new) } }
    }

    private func detail(_ profile: ShellPlayerProfile) -> String {
        var parts = [profiles.isOnline(profile.id) ? ShellStrings.text("Plays online") : ShellStrings.text("Plays offline")]
        if profile.id == activeID { parts.append(ShellStrings.text("Playing now")) }
        return parts.joined(separator: " · ")
    }

    private var manage: some View {
        ScrollViewReader { proxy in
            Form {
                Section {
                    ForEach(players) { profile in
                        Button { model.go(.edit(profile.id)) } label: {
                            HStack(spacing: 12) {
                                profiles.face(profile.id, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(name(profile)).foregroundStyle(.primary).lineLimit(1)
                                    Text(detail(profile)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profiles.edit.\(profile.slot)")
                        .shellTarget("ply.row." + profile.id, radius: 12) { model.go(.edit(profile.id)) }
                        .id("ply.row." + profile.id)
                    }
                } footer: {
                    Text(ShellStrings.text("Each player keeps separate saves and cloud sync. Games with an in-game user picker see all players together."))
                }
                Section {
                    Button { if !isFull { model.go(.new) } } label: {
                        Label(ShellStrings.text("Add profile"), systemImage: "person.badge.plus")
                            .labelStyle(SettingsRowLabelStyle())
                    }
                    .disabled(isFull)
                    .accessibilityIdentifier("profiles.manage.add")
                    .shellTarget("ply.add", enabled: !isFull) { if !isFull { model.go(.new) } }
                    .id("ply.add")
                } footer: {
                    if isFull { Text(ShellStrings.text("8 profiles at most")) }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(ShellPalette.background)
            .onChange(of: focus.id) { _, id in scroll(proxy, to: id) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String?) {
        guard focus.visible, let id, id.hasPrefix("ply.") else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { proxy.scrollTo(id, anchor: .center) }
    }
}

struct ProfileBadge: View {
    let online: Bool

    var body: some View {
        Label(online ? ShellStrings.text("Plays online") : ShellStrings.text("Plays offline"), systemImage: online ? "globe" : "house.fill")
            .labelStyle(.titleAndIcon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(online ? ShellPalette.ready : .secondary)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background((online ? ShellPalette.ready : ShellPalette.muted).opacity(0.16), in: Capsule())
            .lineLimit(1)
    }
}
