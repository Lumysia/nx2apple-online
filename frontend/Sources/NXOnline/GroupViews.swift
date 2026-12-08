import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

struct GroupAvatar: View {
    let group: ChatGroup
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: AvatarAnimals.color(forKey: group.id)) ?? DS.Color.surfaceRaised)
            Image(systemName: "person.3.fill").font(.system(size: size * 0.32, weight: .semibold)).foregroundStyle(Color.white.opacity(0.92))
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(DS.Color.separator))
        .accessibilityHidden(true)
    }
}

extension Localizer {
    func role(_ role: ChatGroup.Role) -> String {
        switch role {
        case .reader: return t("friends.groups.role.reader")
        case .member: return t("friends.groups.role.member")
        case .inviter: return t("friends.groups.role.inviter")
        case .admin: return t("friends.groups.role.admin")
        }
    }
}

struct FriendChecklist: View {
    let players: [OnlinePlayer]
    @Binding var chosen: Set<String>
    let friends: OnlineFriends
    let scope: String

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(players.enumerated()), id: \.element.key) { index, player in
                if index > 0 { CardDivider() }
                row(player)
            }
        }
        .friendsPanel()
    }

    private func row(_ player: OnlinePlayer) -> some View {
        let id = player.key.p2p ?? ""
        let on = chosen.contains(id)
        return Button { toggle(id) } label: {
            HStack(spacing: DS.Space.s) {
                FriendAvatar(player, friends: friends, status: player.presence.status, size: 28)
                Text(player.displayName).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary).lineLimit(1)
                Spacer(minLength: DS.Space.s)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                    .foregroundStyle(on ? DS.Color.accent : DS.Color.textTertiary)
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.displayName)
        .accessibilityAddTraits(on ? .isSelected : [])
        .padTarget("group.pick.\(id)", scope: scope) { toggle(id) }
    }

    private func toggle(_ id: String) {
        if chosen.contains(id) { chosen.remove(id) } else { chosen.insert(id) }
    }
}

struct NewGroupSheet: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject var navigation: OnlineNavigation
    @EnvironmentObject private var loc: Localizer
    @EnvironmentObject private var pad: PadFocus
    @State private var name = ""
    @State private var chosen: Set<String> = []
    @State private var working = false

    static let scope = "group.new"

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool { !trimmed.isEmpty && !chosen.isEmpty && !working }
    private var candidates: [OnlinePlayer] {
        friends.list.friends.filter { $0.key.p2p != nil }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        DSSheet(width: 520, title: loc.t("friends.groups.new")) {
            VStack(alignment: .leading, spacing: DS.Space.m) {
                OnlineField(placeholder: loc.t("friends.groups.name"), text: $name, label: loc.t("friends.groups.name"), onSubmit: create)
                Text(loc.t("friends.groups.pick")).font(DS.Font.bodyStrong).foregroundStyle(DS.Color.textPrimary)
                if candidates.isEmpty {
                    Text(loc.t("friends.groups.noFriends")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ScrollView { FriendChecklist(players: candidates, chosen: $chosen, friends: friends, scope: Self.scope) }
                        .frame(maxHeight: 300)
                }
                if let error = friends.p2p.chatError { DSRowMessageView(.warning(error)) }
            }
        } buttons: {
            DSSheetConfirmButtons(cancelTitle: loc.t("online.friends.cancel"), confirmTitle: loc.t("friends.groups.create"), enabled: valid,
                                  scope: Self.scope, cancel: close, confirm: create)
        }
        .padScope(Self.scope, pad)
        .onAppear { pad.scope = Self.scope }
        .onExitCommand(perform: close)
    }

    private func close() { navigation.creatingGroup = false }

    private func create() {
        guard valid else { return }
        working = true
        Task {
            if let group = await friends.p2p.createGroup(name: trimmed, people: Array(chosen)) {
                close()
                navigation.openChat(with: group.conversation)
            }
            working = false
        }
    }
}

struct GroupPage: View {
    @ObservedObject private var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    @ObservedObject private var navigation: OnlineNavigation
    private let group: ChatGroup
    @EnvironmentObject private var loc: Localizer
    @State private var members: [ChatGroupMember] = []
    @State private var renaming = false
    @State private var nameDraft = ""
    @State private var adding = false
    @State private var chosen: Set<String> = []
    @State private var leaving = false
    private let shown: [ChatGroupMember]?

    init(friends: OnlineFriends, group: ChatGroup, navigation: OnlineNavigation, showing members: [ChatGroupMember]? = nil) {
        _friends = ObservedObject(wrappedValue: friends)
        _p2p = ObservedObject(wrappedValue: friends.p2p)
        _navigation = ObservedObject(wrappedValue: navigation)
        self.group = group
        shown = members
        _members = State(initialValue: members ?? [])
    }

    private var me: String? { p2p.me?.key.p2p }
    private var candidates: [OnlinePlayer] {
        let inside = Set(members.map(\.person))
        return friends.list.friends.filter { $0.key.p2p.map { !inside.contains($0) } ?? false }
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            Button(action: back) { Label(loc.t("friends.profile.back"), systemImage: "chevron.left") }
                .buttonStyle(LauncherSecondaryButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padTarget("group.back", scope: "main", activate: back)
            header
            membersCard
            if group.canAdd { addCard }
            if let error = p2p.chatError { DSRowMessageView(.warning(error)) }
            leaveCard
        }
        .task(id: group) { await reload() }
    }

    private func back() { navigation.groupPage = nil }

    private func reload() async {
        guard shown == nil else { return }
        members = await p2p.members(of: group)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: DS.Space.l) {
            GroupAvatar(group: group, size: 72)
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                if renaming {
                    HStack(spacing: DS.Space.s) {
                        OnlineField(placeholder: group.name, text: $nameDraft, label: loc.t("friends.groups.name"), onSubmit: saveName)
                            .onExitCommand { renaming = false }
                        Button(loc.t("online.friends.nameSave"), action: saveName)
                            .buttonStyle(LauncherSecondaryButtonStyle())
                            .padTarget("group.name.save", scope: "main", activate: saveName)
                    }
                } else {
                    HStack(spacing: DS.Space.xs) {
                        Text(group.name).font(DS.Font.title).foregroundStyle(DS.Color.textPrimary).lineLimit(2)
                        if group.canManage {
                            Button(action: startRenaming) { Image(systemName: "pencil") }
                                .buttonStyle(LauncherIconButtonStyle(size: 28))
                                .help(loc.t("friends.groups.rename")).accessibilityLabel(loc.t("friends.groups.rename"))
                                .padTarget("group.rename", scope: "main", activate: startRenaming)
                        }
                    }
                }
                Text(String(format: loc.t("friends.groups.count"), String(group.members))).font(DS.Font.body).foregroundStyle(DS.Color.textSecondary)
                if let role = group.role {
                    Text(String(format: loc.t("friends.groups.yourRole"), loc.role(role))).font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary)
                }
            }
        }
    }

    private func startRenaming() {
        nameDraft = group.name
        renaming = true
    }

    private func saveName() {
        let draft = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        renaming = false
        guard !draft.isEmpty, draft != group.name else { return }
        Task { await p2p.rename(group, to: draft) }
    }

    private var membersCard: some View {
        CardGroup(loc.t("friends.groups.membersTitle")) {
            ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                if index > 0 { CardDivider() }
                memberRow(member)
            }
        }
    }

    private func memberRow(_ member: ChatGroupMember) -> some View {
        let player = friends.player(person: member.person)
        let mine = member.person == me
        let name = mine ? loc.t("friends.groups.you") : player?.displayName ?? loc.t("friends.chat.someone")
        return HStack(spacing: 0) {
            Group {
                if let player {
                    FriendAvatar(player, friends: friends, status: player.presence.status)
                } else if mine, let me = p2p.me {
                    FriendAvatar(me, friends: friends)
                } else {
                    FriendAvatar(url: nil, name: name, color: AvatarAnimals.color(forKey: member.person))
                }
            }
            .padding(.leading, DS.Space.m)
            PlayerRow(name: name, detail: loc.role(member.role)) {
                if group.canManage && !mine {
                    DSOverflowMenu(label: String(format: loc.t("friends.groups.manageFor"), name), options: options(for: member),
                                   padID: "group.member." + member.person, destructiveValues: ["remove"]) { choose($0, member) }
                }
            }
        }
    }

    private func options(for member: ChatGroupMember) -> [(value: String, label: String)] {
        let roles: [ChatGroup.Role] = [.admin, .inviter, .member, .reader]
        return roles.filter { $0 != member.role }.map { (value: String($0.rawValue), label: String(format: loc.t("friends.groups.setRole"), loc.role($0))) }
            + [(value: "remove", label: loc.t("friends.groups.remove"))]
    }

    private func choose(_ value: String, _ member: ChatGroupMember) {
        Task {
            if value == "remove" {
                await p2p.remove(member.person, from: group)
            } else if let raw = Int(value), let role = ChatGroup.Role(rawValue: raw) {
                await p2p.setRole(role, of: member.person, in: group)
            }
            await reload()
        }
    }

    private var addCard: some View {
        CardGroup(loc.t("friends.groups.add"), footnote: candidates.isEmpty ? loc.t("friends.groups.allIn") : "") {
            if adding && !candidates.isEmpty {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    FriendChecklist(players: candidates, chosen: $chosen, friends: friends, scope: "main")
                    HStack(spacing: DS.Space.s) {
                        Spacer(minLength: 0)
                        Button(loc.t("online.friends.cancel")) { adding = false; chosen = [] }
                            .padTarget("group.add.cancel", scope: "main") { adding = false; chosen = [] }
                        Button(loc.t("friends.groups.addChosen"), action: addChosen)
                            .disabled(chosen.isEmpty)
                            .padTarget("group.add.confirm", scope: "main", enabled: !chosen.isEmpty, activate: addChosen)
                    }
                }
                .padding(DS.Space.m)
            } else {
                CardRow(loc.t("friends.groups.addNote"), detail: "") {
                    Button(loc.t("friends.groups.addPeople")) { adding = true }
                        .disabled(candidates.isEmpty)
                        .padTarget("group.add", scope: "main", enabled: !candidates.isEmpty) { adding = true }
                }
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func addChosen() {
        let people = chosen
        adding = false
        chosen = []
        Task {
            for person in people { await p2p.add(person, to: group) }
            await reload()
        }
    }

    private var leaveCard: some View {
        CardGroup("") {
            if leaving {
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    DSRowMessageView(.warning(String(format: loc.t("friends.groups.leaveAsk"), group.name)))
                    DSSheetConfirmButtons(cancelTitle: loc.t("online.friends.cancel"), confirmTitle: loc.t("friends.groups.leave"),
                                          role: .destructive, scope: "main", cancel: { leaving = false }, confirm: leave)
                }
                .padding(DS.Space.m)
            } else {
                CardRow(loc.t("friends.groups.leave"), detail: loc.t("friends.groups.leaveNote")) {
                    Button(loc.t("friends.groups.leave")) { leaving = true }
                        .buttonStyle(DSDestructiveButtonStyle())
                        .padTarget("group.leave", scope: "main") { leaving = true }
                }
            }
        }
        .buttonStyle(LauncherSecondaryButtonStyle())
    }

    private func leave() {
        leaving = false
        Task {
            await p2p.leave(group)
            navigation.groupPage = nil
            if navigation.chat == group.conversation { navigation.chat = nil }
        }
    }
}
