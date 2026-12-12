import Foundation
import SwiftUI

struct SharedUserID: Sendable, Equatable {
    let folder: URL
    let titleID: String
    let stem: String
    let slot: Int

    var file: URL {
        let title = titleID.uppercased()
        let directory = folder.lastPathComponent.uppercased() == title ? folder : folder.appendingPathComponent(title, isDirectory: true)
        return directory.appendingPathComponent(stem + ".uid")
    }

    func enabled() -> Bool {
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        let placeholder = file.deletingLastPathComponent().appendingPathComponent(".\(file.lastPathComponent).icloud")
        if FileManager.default.fileExists(atPath: placeholder.path) {
            try? FileManager.default.startDownloadingUbiquitousItem(at: file)
            return true
        }
        return FileManager.default.fileExists(atPath: file.path)
    }

    func setEnabled(_ enabled: Bool, home: URL = URL(fileURLWithPath: NSHomeDirectory()), override: String? = ProcessInfo.processInfo.environment["DM_DEVICE_UID"]) throws {
        let access = folder.startAccessingSecurityScopedResource()
        defer { if access { folder.stopAccessingSecurityScopedResource() } }
        if enabled {
            let high = try Self.deviceID(home: home, override: override)
            let value = String(format: "%016llx%016llx\n", high, 0x78626c0000000000 + UInt64(slot))
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(value.utf8).write(to: file, options: .withoutOverwriting)
        } else {
            try FileManager.default.removeItem(at: file)
        }
    }

    private static func deviceID(home: URL, override: String?) throws -> UInt64 {
        if let override, let value = UInt64(override, radix: 16), value != 0 { return value }
        let path = home.appendingPathComponent("Library/Application Support/NX2Apple/device-uid")
        if !FileManager.default.fileExists(atPath: path.path) {
            try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            let value = String(format: "%016llx\n", UInt64.random(in: 1...UInt64.max))
            do { try Data(value.utf8).write(to: path, options: .withoutOverwriting) }
            catch CocoaError.fileWriteFileExists { }
        }
        let text = try String(contentsOf: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = UInt64(text, radix: 16), value != 0 else { throw CocoaError(.fileReadCorruptFile) }
        return value
    }
}

@MainActor public struct SharedUserIDToggle: View {
    @ObservedObject private var profiles = OnlineProfiles.shared
    @Environment(\.scenePhase) private var phase
    @State private var enabled = false
    @State private var busy = false
    @State private var problem: String?
    private let folder: URL
    private let titleID: String
    private let title: String
    private let note: String

    public init(folder: URL, titleID: String, title: String, note: String) {
        self.folder = folder
        self.titleID = titleID
        self.title = title
        self.note = note
    }

    public var body: some View {
        if let player = profiles.known.first(where: { $0.id == profiles.current }), let stem = profiles.saveStem(player.id) {
            let shared = SharedUserID(folder: folder, titleID: titleID, stem: stem, slot: player.slot)
            Toggle(isOn: Binding(get: { enabled }, set: { value in
                busy = true
                Task {
                    do {
                        try await Task.detached { try shared.setEnabled(value) }.value
                        problem = nil
                    } catch {
                        problem = error.localizedDescription
                    }
                    enabled = await Task.detached { shared.enabled() }.value
                    busy = false
                }
            })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text(note).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if let problem { Text(problem).font(.callout).foregroundStyle(.red) }
                }
            }
            .toggleStyle(.switch)
            .accessibilityIdentifier("set.cloud.sharedUserID")
            .disabled(busy)
            .task(id: phase) {
                let value = await Task.detached { shared.enabled() }.value
                if !busy && !Task.isCancelled { enabled = value }
            }
            .id(shared.file)
        }
    }
}
