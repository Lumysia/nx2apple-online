import OnlineKit
import SwiftUI

struct NetworkCheckView: View {
    enum Outcome: Equatable {
        case running
        case report(String)
        case unavailable

        init(_ report: String?) {
            self = report.map(Outcome.report) ?? .unavailable
        }
    }

    var check: @MainActor () async -> String? = { await P2PFriends.shared.networkCheck() }
    @Environment(\.dismiss) private var dismiss
    @State private var run = 0
    @State private var outcome = Outcome.running

    var body: some View {
        NavigationStack {
            Form {
                switch outcome {
                case .running:
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(ShellStrings.text("Checking the network. This takes a few seconds.")).foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("network.running")
                    }
                case .unavailable:
                    Section { Text(ShellStrings.text("Nothing to check yet. This profile is not online, or its player is not ready.")) }
                    again
                case .report(let text):
                    Section {
                        CopyButton(id: "network.copy", title: ShellStrings.text("Copy"), copiedTitle: ShellStrings.text("Copied")) { copy(text) }
                            .accessibilityIdentifier("network.copy")
                        Button { run += 1 } label: { Label(ShellStrings.text("Check again"), systemImage: "arrow.clockwise") }
                            .accessibilityIdentifier("network.again")
                    }
                    Section {
                        ScrollView([.vertical, .horizontal]) {
                            Text(verbatim: text)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                                .fixedSize()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 220, maxHeight: 420)
                        .accessibilityIdentifier("network.report")
                    }
                }
            }
            .onlineForm()
            .onlineTitle(ShellStrings.text("Network check"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ShellStrings.text("Done")) { dismiss() }.accessibilityIdentifier("network.done")
                }
            }
        }
        .onlineSheet()
        .presentationSizing(.page)
        .task(id: run) {
            outcome = .running
            outcome = Outcome(await check())
        }
    }

    private var again: some View {
        Section {
            Button { run += 1 } label: { Label(ShellStrings.text("Check again"), systemImage: "arrow.clockwise") }
                .accessibilityIdentifier("network.again")
        }
    }

    private func copy(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #endif
        CopyFeedback.shared.flash("network.copy")
    }
}
