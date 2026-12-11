import BurrowModel
import OnlineKit
import SwiftUI

extension View {
    func onlinePrimaryButton() -> some View {
        buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black)
    }

    func onlineForm() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(ShellPalette.background)
    }

    func onlineList() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(ShellPalette.background)
        #else
        listStyle(.inset)
            .scrollContentBackground(.hidden)
            .background(ShellPalette.background)
        #endif
    }

    func onlineSheet(_ focus: String, back: (() -> Void)? = nil) -> some View {
        tint(ShellPalette.cream)
            .preferredColorScheme(.dark)
            .presentationBackground(ShellPalette.background)
            .onlineFocus(focus, back: back)
    }

    func onlineDestructiveButton() -> some View {
        buttonStyle(.borderedProminent).tint(.red)
    }

    func onlineRow(selected: Bool = false) -> some View {
        listRowBackground(selected ? ShellPalette.cream.opacity(0.22) : Color(red: 0.11, green: 0.11, blue: 0.118))
    }

    func onlineTitle(_ title: String) -> some View {
        navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
    }
}

struct CountBadge: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text(count > 9 ? "9+" : String(count))
                .font(.caption2.bold()).monospacedDigit().foregroundStyle(.white)
                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                .background(Color.red, in: Capsule())
                .accessibilityHidden(true)
        }
    }
}

struct CountedHeader: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(verbatim: String(count)).monospacedDigit()
        }
    }
}

struct SettingsLinkRow: View {
    let title: String
    let symbol: String
    var value: String?

    var body: some View {
        LabeledContent {
            if let value { Text(verbatim: value).monospacedDigit() }
        } label: {
            Label(title, systemImage: symbol).labelStyle(SettingsRowLabelStyle())
        }
    }
}

struct GroupPicture: View {
    let key: String
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(Color(profileHex: Look.color(forKey: key)) ?? ShellPalette.muted.opacity(0.35))
            Image(systemName: "person.3.fill")
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct DestructiveRowButtons: View {
    struct Item: Identifiable {
        let title: String
        let symbol: String
        let id: String
        let action: () -> Void
    }

    let items: [Item]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { buttons }
            VStack(spacing: 10) { buttons }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }

    private var buttons: some View {
        ForEach(items) { item in
            Button(role: .destructive, action: item.action) {
                Label(item.title, systemImage: item.symbol)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 26)
            }
            .onlineDestructiveButton()
            .controlSize(.large)
            .accessibilityIdentifier(item.id)
            .shellTarget("onl." + item.id, radius: ShellFocusTarget.capsule, action: item.action)
        }
    }
}
