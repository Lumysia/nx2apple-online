import OnlineKit
import SwiftUI

struct FriendPickerRows: View {
    let candidates: [OnlinePlayer]
    @Binding var picked: Set<String>
    @ObservedObject var friends: OnlineFriends

    var body: some View {
        ForEach(candidates) { player in
            if let person = player.key.p2p {
                let chosen = picked.contains(person)
                Button { toggle(person) } label: {
                    HStack(spacing: 12) {
                        FriendPicture(player: player, friends: friends, size: 36)
                        Text(player.displayName).foregroundStyle(.primary).lineLimit(1)
                        Spacer(minLength: 8)
                        Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                            .font(.title3).foregroundStyle(chosen ? ShellPalette.cream : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("group.pick.\(player.key.tag)")
                .shellTarget("onl.group.pick.\(player.key.tag)") { toggle(person) }
            }
        }
    }

    private func toggle(_ person: String) {
        if !picked.insert(person).inserted { picked.remove(person) }
    }
}

struct NewGroupSheet: View {
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    let created: (ChatGroup) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var picked: Set<String> = []
    @State private var busy = false
    @State private var failed = false

    init(friends: OnlineFriends, created: @escaping (ChatGroup) -> Void) {
        self.friends = friends
        p2p = friends.p2p
        self.created = created
    }

    private var valid: Bool { !busy && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !picked.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(ShellStrings.text("Group name"), text: $name)
                        .submitLabel(.done)
                        .accessibilityIdentifier("group.name")
                }
                Section {
                    FriendPickerRows(candidates: friends.list.sortedFriends, picked: $picked, friends: friends)
                } header: {
                    Text(ShellStrings.text("Friends"))
                } footer: {
                    if friends.list.friends.isEmpty {
                        Text(ShellStrings.text("Add a friend first, then make a group with them."))
                    } else if failed {
                        Text(p2p.chatError ?? ShellStrings.text("The group could not be made.")).foregroundStyle(ShellPalette.attention)
                    }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("New group"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Cancel")) { dismiss() }
                        .shellTarget("onl.group.cancel", radius: ShellFocusTarget.capsule) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Create"), action: create)
                        .disabled(!valid)
                        .accessibilityIdentifier("group.create")
                        .shellTarget("onl.group.create", enabled: valid, radius: ShellFocusTarget.capsule, action: create)
                }
            }
        }
        .onlineSheet("onl.group.cancel")
        .presentationDetents([.large])
    }

    private func create() {
        guard valid else { return }
        busy = true
        failed = false
        Task {
            if let made = await p2p.createGroup(name: name, people: Array(picked)) {
                created(made)
                dismiss()
            } else {
                failed = true
            }
            busy = false
        }
    }
}

struct AddToGroupSheet: View {
    let group: ChatGroup
    let present: Set<String>
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    let finished: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []
    @State private var busy = false

    init(group: ChatGroup, present: Set<String>, friends: OnlineFriends, finished: @escaping () -> Void) {
        self.group = group
        self.present = present
        self.friends = friends
        p2p = friends.p2p
        self.finished = finished
    }

    private var candidates: [OnlinePlayer] { friends.list.sortedFriends.filter { !present.contains($0.key.p2p ?? "") } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    FriendPickerRows(candidates: candidates, picked: $picked, friends: friends)
                } footer: {
                    if candidates.isEmpty { Text(ShellStrings.text("All your friends are in this group.")) }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Add people"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ShellStrings.text("Cancel")) { dismiss() }
                        .shellTarget("onl.group.add.cancel", radius: ShellFocusTarget.capsule) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Add"), action: add)
                        .disabled(picked.isEmpty || busy)
                        .accessibilityIdentifier("group.add.confirm")
                        .shellTarget("onl.group.add.confirm", enabled: !picked.isEmpty && !busy, radius: ShellFocusTarget.capsule, action: add)
                }
            }
        }
        .onlineSheet("onl.group.add.cancel")
        .presentationDetents([.large])
    }

    private func add() {
        guard !picked.isEmpty, !busy else { return }
        busy = true
        let people = Array(picked)
        Task {
            for person in people { await p2p.add(person, to: group) }
            busy = false
            finished()
            dismiss()
        }
    }
}

struct GroupInfoView: View {
    let conversation: String
    @ObservedObject var friends: OnlineFriends
    @ObservedObject private var p2p: P2PFriends
    let leave: () -> Void
    @State private var members: [ChatGroupMember]
    @State private var nameDraft = ""
    @State private var adding = false
    @State private var removing: ChatGroupMember?
    @State private var leaving = false
    @FocusState private var naming: Bool

    init(conversation: String, friends: OnlineFriends = .shared, members: [ChatGroupMember] = [], leave: @escaping () -> Void = {}) {
        self.conversation = conversation
        self.friends = friends
        p2p = friends.p2p
        self.leave = leave
        _members = State(initialValue: members)
    }

    private var group: ChatGroup? { p2p.group(conversation) }
    private var mine: String? { p2p.me?.key.p2p }

    var body: some View {
        Form {
            if let group {
                headerSection(group)
                if group.canManage { nameSection(group) }
                membersSection(group)
                leaveSection(group)
            }
        }
        .onlineForm()
        .onlineTitle(ShellStrings.text("Group details"))
        .task { await reload() }
        .onChange(of: group?.members) { Task { await reload() } }
        .onChange(of: naming) { _, focused in if !focused { rename() } }
        .onDisappear(perform: rename)
        .confirmationDialog(removeQuestion, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            if let member = removing, let group {
                Button(ShellStrings.text("Remove from the group"), role: .destructive) {
                    Task {
                        await p2p.remove(member.person, from: group)
                        await reload()
                    }
                }
            }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        }
        .confirmationDialog(leaveQuestion, isPresented: $leaving, titleVisibility: .visible) {
            if let group {
                Button(ShellStrings.text("Leave group"), role: .destructive) {
                    Task {
                        await p2p.leave(group)
                        leave()
                    }
                }
            }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        }
    }

    private func headerSection(_ group: ChatGroup) -> some View {
        Section {
            VStack(spacing: 8) {
                GroupPicture(key: group.id, size: 104)
                Text(group.name).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                Text(ShellStrings.text("\(String(group.members)) members")).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    private func nameSection(_ group: ChatGroup) -> some View {
        Section {
            TextField(group.name, text: $nameDraft)
                .focused($naming)
                .submitLabel(.done)
                .onSubmit(rename)
                .accessibilityIdentifier("group.rename")
        } header: {
            Text(ShellStrings.text("Group name"))
        }
        .onAppear { nameDraft = group.name }
    }

    private func membersSection(_ group: ChatGroup) -> some View {
        Section {
            ForEach(members) { member in memberRow(member, group: group) }
            if group.canAdd {
                Button { adding = true } label: {
                    Label(ShellStrings.text("Add people"), systemImage: "plus").labelStyle(SettingsRowLabelStyle())
                }
                .accessibilityIdentifier("group.add")
                .shellTarget("onl.group.add") { adding = true }
                .sheet(isPresented: $adding) {
                    AddToGroupSheet(group: group, present: Set(members.map(\.person)), friends: friends) { Task { await reload() } }
                }
            }
        } header: {
            CountedHeader(title: ShellStrings.text("Members"), count: group.members)
        } footer: {
            if let error = p2p.chatError { Text(error).foregroundStyle(ShellPalette.attention) }
        }
    }

    private func memberRow(_ member: ChatGroupMember, group: ChatGroup) -> some View {
        let itsMe = member.person == mine
        let player = itsMe ? friends.me : friends.player(person: member.person)
        return HStack(spacing: 12) {
            if itsMe {
                MyPicture(size: 40, status: player?.presence.status)
            } else {
                FriendPicture(player: player, friends: friends, size: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(itsMe ? ShellStrings.text("You") : player?.displayName ?? ShellStrings.text("Someone")).lineLimit(1)
                Text(Self.roleName(member.role)).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if group.canManage, !itsMe {
                Menu {
                    Picker(ShellStrings.text("Role: \(Self.roleName(member.role))"), selection: Binding(
                        get: { member.role },
                        set: { role in
                            Task {
                                await p2p.setRole(role, of: member.person, in: group)
                                await reload()
                            }
                        })) {
                        ForEach(Self.roles, id: \.self) { Text(Self.roleName($0)).tag($0) }
                    }
                    .pickerStyle(.inline)
                    Button(role: .destructive) { removing = member } label: {
                        Label(ShellStrings.text("Remove from the group"), systemImage: "person.badge.minus")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(ShellStrings.text("More options"))
                .accessibilityIdentifier("group.member.menu.\(member.person)")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func leaveSection(_ group: ChatGroup) -> some View {
        Section {
            Button(role: .destructive) { leaving = true } label: {
                Label(ShellStrings.text("Leave group"), systemImage: "rectangle.portrait.and.arrow.right")
                    .labelStyle(SettingsRowLabelStyle()).foregroundStyle(.red)
            }
            .accessibilityIdentifier("group.leave")
            .shellTarget("onl.group.leave") { leaving = true }
        }
    }

    private var removeQuestion: String {
        let name = removing.flatMap { friends.player(person: $0.person)?.displayName } ?? ShellStrings.text("Someone")
        return ShellStrings.text("Remove \(name) from \(group?.name ?? "")?")
    }

    private var leaveQuestion: String {
        ShellStrings.text("Leave \(group?.name ?? "")? You stop getting its messages.")
    }

    private func reload() async {
        guard let group else { return }
        let loaded = await p2p.members(of: group)
        if !loaded.isEmpty { members = loaded }
    }

    private func rename() {
        guard let group, group.canManage else { return }
        let draft = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty, draft != group.name else { return }
        Task { await p2p.rename(group, to: draft) }
    }

    static let roles: [ChatGroup.Role] = [.admin, .inviter, .member, .reader]

    static func roleName(_ role: ChatGroup.Role) -> String {
        switch role {
        case .admin: ShellStrings.text("Admin")
        case .inviter: ShellStrings.text("Can add people")
        case .member: ShellStrings.text("Member")
        case .reader: ShellStrings.text("Can only read")
        }
    }
}
