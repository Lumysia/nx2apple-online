import NextendoKit
import PhotosUI
import SwiftUI

struct ProfileEditorView: View {
    let players: [ShellPlayerProfile]
    let editing: ShellPlayerProfile?
    var onCreate: (String) -> Bool
    var onRename: (Int, String) -> Bool
    var onRemove: (Int) -> Void
    var onClose: () -> Void
    var onOpenFriends: () -> Void
    var onModalPresentedChange: ((Bool) -> Void)?

    @ObservedObject private var model = ProfileSwitch.shared
    @ObservedObject private var profiles = OnlineProfiles.shared
    @Environment(\.shellFocus) private var focus
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    @State private var animal = AvatarAnimals.names.randomElement() ?? "Otter"
    @State private var photo: Data?
    @State private var pictureChanged = false
    @State private var online = true
    @State private var loaded = false
    @State private var choosingPhoto = false
    @State private var photoItem: PhotosPickerItem?
    @State private var removing = false
    @FocusState private var nameFocused: Bool

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func shown(_ profile: ShellPlayerProfile) -> String { profile.name.isEmpty ? ShellStrings.text("Player 1") : profile.name }
    private var nameValid: Bool { ShellPlayerValidation.isValidNickname(trimmed) }
    private var nameTaken: Bool {
        players.contains { $0.slot != editing?.slot && shown($0).caseInsensitiveCompare(trimmed) == .orderedSame }
    }
    private var valid: Bool { nameValid && !nameTaken }
    private var problem: String? {
        guard !trimmed.isEmpty, !valid else { return nil }
        return nameValid ? ShellStrings.text("Another profile already has this name.")
                         : ShellStrings.text("Enter a unique name up to 32 UTF-8 bytes without control characters.")
    }
    private var colorKey: String { editing.map { profiles.lookKey($0.id) } ?? ShellPlayerValidation.slug(for: trimmed, taken: Set(players.map(\.id))) }
    private var wasOnline: Bool { editing.map { profiles.isOnline($0.id) } ?? false }
    private var photoImage: CGImage? { photo.flatMap { ProfilePictures.image($0) } }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                Section {
                    VStack(spacing: 14) {
                        ProfilePicture(image: photoImage, animal: animal, color: AvatarAnimals.color(forKey: colorKey), size: 104)
                            .frame(maxWidth: .infinity)
                        TextField(ShellStrings.text("Your name"), text: $name)
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .submitLabel(.done)
                            .focused($nameFocused)
                            .padding(.horizontal, 14).frame(minHeight: 46)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                            .accessibilityLabel(ShellStrings.text("Name"))
                            .accessibilityIdentifier("profiles.name")
                            .shellTarget("ply.name") { nameFocused = true }
                    }
                    .padding(.vertical, 6)
                    .id("ply.name")
                } footer: {
                    if let problem { Text(problem).foregroundStyle(ShellPalette.attention) }
                }

                Section {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(AvatarAnimals.names, id: \.self) { option in
                            let chosen = photo == nil && animal == option
                            Button { choose(option) } label: {
                                ProfilePicture(image: nil, animal: option, color: AvatarAnimals.color(forKey: colorKey), size: 42)
                                    .padding(3)
                                    .overlay(Circle().strokeBorder(chosen ? ShellPalette.cream : .clear, lineWidth: 2.5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option)
                            .accessibilityAddTraits(chosen ? .isSelected : [])
                            .shellTarget("ply.animal." + option, radius: 24) { choose(option) }
                            .id("ply.animal." + option)
                        }
                    }
                    .padding(.vertical, 6)
                    Button { choosingPhoto = true } label: {
                        Label(photo == nil ? ShellStrings.text("Choose a photo…") : ShellStrings.text("Change photo…"), systemImage: "photo")
                            .labelStyle(SettingsRowLabelStyle())
                    }
                    .accessibilityIdentifier("profiles.photo")
                    .shellTarget("ply.photo") { choosingPhoto = true }
                    .id("ply.photo")
                    if photo != nil {
                        Button { choose(animal) } label: {
                            Label(ShellStrings.text("Use an animal"), systemImage: "pawprint")
                                .labelStyle(SettingsRowLabelStyle())
                        }
                        .accessibilityIdentifier("profiles.photoRemove")
                        .shellTarget("ply.photoRemove") { choose(animal) }
                        .id("ply.photoRemove")
                    }
                } header: {
                    Text(ShellStrings.text("Profile picture"))
                }

                Section {
                    Toggle(isOn: $online) {
                        Text(ShellStrings.text("Play online with friends"))
                    }
                    .toggleStyle(NativeCreamToggleStyle())
                    .accessibilityIdentifier("profiles.online")
                    .shellTarget("ply.online") { online.toggle() }
                    .id("ply.online")
                } footer: {
                    Text(onlineNote).foregroundStyle(editing != nil && wasOnline && !online ? ShellPalette.attention : .secondary)
                }

                Section {
                    Button(action: save) {
                        Text(editing == nil ? ShellStrings.text("Create") : ShellStrings.text("Save"))
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(ShellPalette.cream)
                    .foregroundStyle(.black)
                    .disabled(!valid)
                    .accessibilityIdentifier("profiles.save")
                    .shellTarget("ply.save", enabled: valid, radius: ShellFocusTarget.capsule, action: save)
                    .id("ply.save")
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if let editing, !editing.isDefault {
                    Section {
                        Button(role: .destructive) { removing = true } label: {
                            Label(ShellStrings.text("Remove profile"), systemImage: "trash")
                                .labelStyle(SettingsRowLabelStyle())
                                .foregroundStyle(.red)
                        }
                        .accessibilityIdentifier("profiles.remove")
                        .shellTarget("ply.remove") { removing = true }
                        .id("ply.remove")
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(ShellPalette.background)
            .onChange(of: focus.id) { _, id in
                guard focus.visible, let id, id.hasPrefix("ply.") else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .photosPicker(isPresented: $choosingPhoto, selection: $photoItem, matching: .images, photoLibrary: .shared())
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self), let square = AvatarSquare.jpeg(data, side: 512) else { return }
                photo = square
                pictureChanged = true
            }
        }
        .confirmationDialog(removeQuestion, isPresented: $removing, titleVisibility: .visible) {
            if let editing {
                Button(ShellStrings.text("Remove"), role: .destructive) { remove(editing) }
                    .accessibilityIdentifier("profiles.remove.confirm")
            }
            Button(ShellStrings.text("Cancel"), role: .cancel) {}
        } message: {
            Text(wasOnline ? ShellStrings.text("Their saves stay on this device, and their online player stays on their other devices.")
                           : ShellStrings.text("Their saves stay on this device and are not deleted."))
        }
        .onChange(of: choosingPhoto || removing) { _, presented in onModalPresentedChange?(presented) }
        .onDisappear { onModalPresentedChange?(false) }
        .onAppear(perform: load)
    }

    private var onlineNote: String {
        if editing != nil {
            if wasOnline && !online { return ShellStrings.text("This device leaves the profile's online player. The player keeps its friends and other devices, and saves stop syncing here.") }
            if !wasOnline && online { return ShellStrings.text("After saving, Friends lets you make this profile's player or link one you already have.") }
        }
        return online ? ShellStrings.text("Add friends, play together in rooms and keep saves in step on your other devices.")
                      : ShellStrings.text("This profile plays on this device only. You can take it online later.")
    }

    private var removeQuestion: String {
        let name = editing.map(shown) ?? ""
        return ShellStrings.text("Remove \(name)?")
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let editing else { return }
        name = shown(editing)
        animal = profiles.animal(editing.id)
        photo = profiles.picture(editing.id).flatMap { try? Data(contentsOf: $0) }
        online = profiles.isOnline(editing.id)
    }

    private func choose(_ option: String) {
        animal = option
        photo = nil
        pictureChanged = true
    }

    private func save() {
        guard valid else { return }
        guard let editing else {
            guard model.create(name: name, online: online, animal: animal, photo: photo, players: players, make: onCreate) else { return }
            model.reset()
            if online { onOpenFriends() } else { onClose() }
            return
        }
        let joining = !wasOnline && online && editing.id == profiles.current
        if trimmed != shown(editing), onRename(editing.slot, trimmed) { profiles.renamed(editing.id, to: trimmed) }
        if pictureChanged { model.setPicture(editing.id, animal: animal, photo: photo) }
        model.setOnline(editing.id, online)
        if joining {
            model.reset()
            onOpenFriends()
        } else {
            model.go(.manage)
        }
    }

    private func remove(_ profile: ShellPlayerProfile) {
        model.go(.manage)
        onRemove(profile.slot)
    }
}
