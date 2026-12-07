import SwiftUI
import NXCore
import NXLauncher
import NXModel
import NextendoKit

@MainActor
final class RoomChatSeen: ObservableObject {
    static let shared = RoomChatSeen()
    @Published private(set) var seen: [String: Int] = [:]

    func read(_ room: OnlineRoom) {
        guard let last = room.lines.last?.id, seen[room.code] != last else { return }
        seen[room.code] = last
    }

    func unread(_ room: OnlineRoom) -> Bool {
        guard let last = room.lines.last, last.slot != room.me?.slot else { return false }
        return last.id > (seen[room.code] ?? 0)
    }
}

struct RoomChat: View {
    @ObservedObject var p2p: P2PFriends
    let room: OnlineRoom
    @EnvironmentObject private var loc: Localizer
    @State private var draft = ""
    @State private var failed = false
    @FocusState private var typing: Bool

    static let counterFrom = P2PFriends.roomLineLimit - 64

    private var bytes: Int { draft.trimmingCharacters(in: .whitespacesAndNewlines).utf8.count }
    private var tooLong: Bool { bytes > P2PFriends.roomLineLimit }
    private var locale: Locale { Locale(identifier: loc.lang.locales.first ?? loc.lang.code) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(loc.t("nextendo.rooms.chat.title")).font(DS.Font.callout).foregroundStyle(DS.Color.textSecondary)
            if room.lines.isEmpty {
                Text(loc.t("nextendo.rooms.chat.empty")).font(DS.Font.callout).foregroundStyle(DS.Color.textTertiary)
            } else {
                lines
            }
            field
            if tooLong {
                Text(loc.t("nextendo.rooms.chat.tooLong")).font(DS.Font.footnote).foregroundStyle(DS.Color.statusError)
            } else if failed {
                Text(p2p.chatError ?? loc.t("nextendo.rooms.chat.failed")).font(DS.Font.footnote).foregroundStyle(DS.Color.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { RoomChatSeen.shared.read(room) }
        .onChange(of: room.lines.last?.id) { _ in RoomChatSeen.shared.read(room) }
    }

    private var lines: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: DS.Space.xxs) {
                    ForEach(room.lines) { line in
                        row(line).id(line.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(CGFloat(room.lines.count) * 22 + 4, 150))
            .onAppear { if let last = room.lines.last?.id { proxy.scrollTo(last, anchor: .bottom) } }
            .onChange(of: room.lines.last?.id) { last in
                guard let last else { return }
                withAnimation(.easeOut(duration: DS.Motion.standard)) { proxy.scrollTo(last, anchor: .bottom) }
            }
        }
    }

    private func row(_ line: RoomLine) -> some View {
        let mine = line.slot == room.me?.slot
        let name = Text(line.name.isEmpty ? "…" : line.name).font(DS.Font.bodyStrong).foregroundColor(color(line))
        let said = Text("  " + line.text).font(DS.Font.body).foregroundColor(DS.Color.textPrimary)
        return (name + said)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DS.Space.xs).padding(.vertical, 2)
            .background(mine ? DS.Color.surfaceRaised : .clear, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .help(line.sent.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(mine ? "\(line.name) (\(loc.t("nextendo.rooms.you"))): \(line.text)" : "\(line.name): \(line.text)")
    }

    private func color(_ line: RoomLine) -> Color {
        if line.slot == room.me?.slot { return DS.Color.accent }
        let person = room.everyone.first { $0.slot == line.slot }?.person ?? line.name
        return Color(profileHex: AvatarAnimals.color(forKey: person)) ?? DS.Color.textSecondary
    }

    private var field: some View {
        HStack(spacing: DS.Space.xs) {
            TextField(loc.t("nextendo.rooms.chat.placeholder"), text: $draft)
                .textFieldStyle(.plain).font(DS.Font.body).foregroundStyle(DS.Color.textPrimary)
                .focused($typing)
                .onSubmit(say)
                .accessibilityLabel(loc.t("nextendo.rooms.chat.placeholder"))
                .accessibilityHint(loc.t("nextendo.rooms.chat.returnSends"))
            if bytes >= Self.counterFrom {
                Text(String(P2PFriends.roomLineLimit - bytes)).font(DS.Font.footnote).monospacedDigit()
                    .foregroundStyle(tooLong ? DS.Color.statusError : DS.Color.textTertiary)
                    .accessibilityLabel(String(format: loc.t("nextendo.rooms.chat.left"), String(max(P2PFriends.roomLineLimit - bytes, 0))))
            }
        }
        .padding(.horizontal, DS.Space.s).frame(height: LauncherControl.height)
        .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
        .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(tooLong ? DS.Color.statusError : typing ? DS.Color.accent : DS.Color.separator))
        .padTarget("rooms.chat.field", scope: "main", radius: DS.Radius.chip) { typing = true }
    }

    private func say() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !tooLong else { return }
        draft = ""
        failed = false
        Task {
            if !(await p2p.say(text)) {
                failed = true
                if draft.isEmpty { draft = text }
            }
            typing = true
        }
    }
}
