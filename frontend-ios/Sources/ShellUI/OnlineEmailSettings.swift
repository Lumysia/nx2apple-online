import BurrowKit
import BurrowModel
import OnlineKit
import SwiftUI

struct EmailSettingsSections: View {
    @ObservedObject var p2p: P2PFriends
    @State private var draft = ""
    @State private var outcome: MailRelays.Added?

    private var on: Bool { p2p.mail?.on ?? false }
    private var canAdd: Bool { p2p.mail != nil && !draft.trimmingCharacters(in: .whitespaces).isEmpty }
    private var canRestore: Bool {
        p2p.mail != nil && (!MailRelays.usesDefaults(p2p.mailServers, defaults: p2p.mailDefaults) || p2p.mail?.account != nil)
    }

    var body: some View {
        Section {
            Toggle(ShellStrings.text("Also deliver by email when friends are offline"), isOn: Binding(get: { on }, set: setOn))
                .toggleStyle(NativeCreamToggleStyle())
                .disabled(p2p.mail == nil)
                .accessibilityIdentifier("mail.on")
                .shellTarget("onl.mail.on", enabled: p2p.mail != nil) { setOn(!on) }
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent(ShellStrings.text("Status")) {
                    HStack(spacing: 6) {
                        Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
                        Text(state).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                }
                ForEach(detail, id: \.self) { line in
                    Text(line).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(ShellStrings.text("Email delivery"))
        } footer: {
            Text(ShellStrings.text("Messages stay end-to-end encrypted. The email servers only see which address writes to which, when, and roughly how big."))
        }
        Section {
            ForEach(p2p.mailServers, id: \.self) { server in row(server) }
            if !MailRelays.canRemove(from: p2p.mailServers) {
                Text(ShellStrings.text("Keep at least one email server.")).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                TextField("nine.testrun.org", text: $draft)
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit(add)
                    .accessibilityLabel(ShellStrings.text("Email server"))
                    .accessibilityIdentifier("mail.address")
                Button(ShellStrings.text("Add"), action: add)
                    .buttonStyle(.bordered).controlSize(.small)
                    .disabled(!canAdd)
                    .accessibilityIdentifier("mail.add")
                    .shellTarget("onl.mail.add", enabled: canAdd, radius: ShellFocusTarget.capsule, action: add)
            }
            switch outcome {
            case .notAServer?:
                Text(ShellStrings.text("That isn’t a server name. Type one like nine.testrun.org.")).font(.footnote).foregroundStyle(.orange)
            case .already?:
                Text(ShellStrings.text("This one is already in the list.")).font(.footnote).foregroundStyle(.secondary)
            case .added?, nil:
                EmptyView()
            }
            if canRestore {
                Button(ShellStrings.text("Restore defaults"), action: restore)
                    .accessibilityIdentifier("mail.restore")
                    .shellTarget("onl.mail.restore", action: restore)
            }
        } header: {
            Text(ShellStrings.text("Email servers (chatmail)"))
        }
        .onChange(of: draft) { _, _ in outcome = nil }
        MailAccountSection(p2p: p2p)
            .onAppear { p2p.loadMail() }
    }

    private var state: String {
        guard let status = p2p.mailStatus else { return ShellStrings.text("Off") }
        switch status.state {
        case .off: return ShellStrings.text("Off")
        case .starting: return ShellStrings.text("Connecting…")
        case .ready: return status.address.map { ShellStrings.text("Ready · \($0)") } ?? ShellStrings.text("Ready")
        case .failing: return ShellStrings.text("Not reachable right now")
        }
    }

    private var color: Color {
        switch p2p.mailStatus?.state {
        case .ready?: .green
        case .starting?: .yellow
        case .failing?: .red
        case .off?, nil: .gray
        }
    }

    private var detail: [String] {
        guard let status = p2p.mailStatus else { return [] }
        var lines: [String] = []
        if status.state == .failing, !status.note.isEmpty { lines.append(status.note) }
        if let received = status.received { lines.append(ShellStrings.text("Last mail in: \(Self.when(received))")) }
        if let sent = status.sent { lines.append(ShellStrings.text("Last mail out: \(Self.when(sent))")) }
        return lines
    }

    private static func when(_ seconds: UInt64) -> String {
        Date(timeIntervalSince1970: TimeInterval(seconds)).formatted(.relative(presentation: .named))
    }

    private func row(_ server: String) -> some View {
        let removable = MailRelays.canRemove(from: p2p.mailServers)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: server).font(.footnote.monospaced()).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                if MailRelays.server(ofAddress: p2p.mailStatus?.address) == server {
                    Text(ShellStrings.text("In use")).font(.caption).foregroundStyle(.green)
                } else if p2p.mailDefaults.contains(server) {
                    Text(ShellStrings.text("Default")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            Button(ShellStrings.text("Remove"), role: .destructive) { remove(server) }
                .onlineDestructiveButton().controlSize(.small)
                .disabled(!removable)
                .accessibilityIdentifier("mail.remove.\(server)")
                .shellTarget("onl.mail.remove.\(server)", enabled: removable, radius: ShellFocusTarget.capsule) { remove(server) }
        }
    }

    private func setOn(_ on: Bool) { Task { await p2p.setMailOn(on) } }

    private func add() {
        let text = draft
        guard canAdd else { return }
        Task {
            let result = await p2p.addMailServer(text)
            guard draft == text else { return }
            outcome = result
            if result == .added { draft = "" }
        }
    }

    private func remove(_ server: String) { Task { await p2p.removeMailServer(server) } }

    private func restore() { Task { await p2p.restoreMailServers() } }
}

struct MailAccountSection: View {
    @ObservedObject var p2p: P2PFriends
    @State private var open = false
    @State private var form = MailAccountForm()
    @State private var saving = false
    @State private var shown: MailAccountForm.Problem?
    @State private var stopping = false
    @FocusState private var addressFocused: Bool

    private var saved: MailAccount? { p2p.mail?.account }
    private var canSave: Bool { !saving && p2p.mail != nil }

    var body: some View {
        Section {
            Button(action: toggle) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ShellStrings.text("Use my own email account")).foregroundStyle(.primary)
                        Text(saved.map { ShellStrings.text("In use: \($0.address)") } ?? ShellStrings.text("Any IMAP/SMTP account, instead of the chatmail servers."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").rotationEffect(.degrees(open ? 90 : 0)).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("mail.ownAccount")
            .shellTarget("onl.mail.ownAccount", action: toggle)
            if open {
                field(ShellStrings.text("Email address"), "me@example.org", $form.address, problem: .address)
                    #if os(iOS)
                    .keyboardType(.emailAddress)
                    #endif
                    .focused($addressFocused)
                    .onChange(of: addressFocused) { _, focused in if !focused { form.suggestServers() } }
                field(ShellStrings.text("Login"), ShellStrings.text("Login (the address if empty)"), $form.login)
                VStack(alignment: .leading, spacing: 4) {
                    SecureField(ShellStrings.text("Password"), text: $form.password)
                        .accessibilityIdentifier("mail.password")
                        .overlay { problemRing(.password) }
                    if form.keepsSavedPassword {
                        Text(ShellStrings.text("Leave it empty to keep the saved password.")).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                server("IMAP", host: $form.imapHost, port: $form.imapPort, security: $form.imapSecurity, problems: (.imapHost, .imapPort))
                server("SMTP", host: $form.smtpHost, port: $form.smtpPort, security: $form.smtpSecurity, problems: (.smtpHost, .smtpPort))
                if let shown {
                    Text(Self.text(shown)).font(.footnote).foregroundStyle(.orange)
                }
                HStack(spacing: 10) {
                    if saved != nil {
                        Button(ShellStrings.text("Stop using it"), role: .destructive) { stopping = true }
                            .onlineDestructiveButton()
                            .accessibilityIdentifier("mail.stopAccount")
                            .shellTarget("onl.mail.stopAccount", radius: ShellFocusTarget.capsule) { stopping = true }
                            .confirmationDialog(ShellStrings.text("Stop using it"), isPresented: $stopping, titleVisibility: .visible) {
                                Button(ShellStrings.text("Stop using it"), role: .destructive, action: stop)
                                Button(ShellStrings.text("Cancel"), role: .cancel) {}
                            } message: {
                                Text(ShellStrings.text("The saved login and password are deleted from this device, and email goes through the chatmail servers again."))
                            }
                    }
                    Spacer(minLength: 8)
                    if saving { ProgressView() }
                    Button(ShellStrings.text("Save"), action: save)
                        .buttonStyle(.borderedProminent).tint(ShellPalette.cream).foregroundStyle(.black)
                        .disabled(!canSave)
                        .accessibilityIdentifier("mail.saveAccount")
                        .shellTarget("onl.mail.saveAccount", enabled: canSave, radius: ShellFocusTarget.capsule, action: save)
                }
            }
        }
        .onChange(of: form) { _, _ in shown = nil }
    }

    static func text(_ problem: MailAccountForm.Problem) -> String {
        switch problem {
        case .address: ShellStrings.text("Type the whole address, like me@example.org.")
        case .imapHost, .smtpHost: ShellStrings.text("That isn’t a server name. Type one like mail.example.org.")
        case .imapPort, .smtpPort: ShellStrings.text("A port is a number from 1 to 65535.")
        case .password: ShellStrings.text("Type the password for this address and login.")
        }
    }

    private func problemRing(_ problem: MailAccountForm.Problem) -> some View {
        RoundedRectangle(cornerRadius: 6).strokeBorder(shown == problem ? Color.red : .clear).padding(-4).allowsHitTesting(false)
    }

    private func field(_ label: String, _ placeholder: String, _ text: Binding<String>, problem: MailAccountForm.Problem? = nil) -> some View {
        TextField(placeholder, text: text)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .accessibilityLabel(label)
            .overlay { if let problem { problemRing(problem) } }
    }

    private func server(_ name: String, host: Binding<String>, port: Binding<String>, security: Binding<MailSecurity>,
                        problems: (MailAccountForm.Problem, MailAccountForm.Problem)) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: name).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                field(ShellStrings.text("Server"), "mail.example.org", host, problem: problems.0)
                    #if os(iOS)
                    .keyboardType(.URL)
                    #endif
                field(ShellStrings.text("Port"), "993", port, problem: problems.1)
                    #if os(iOS)
                    .keyboardType(.numberPad)
                    #endif
                    .frame(width: 64)
            }
            Picker(ShellStrings.text("\(name) security"), selection: security) {
                Text(verbatim: "TLS").tag(MailSecurity.tls)
                Text(verbatim: "STARTTLS").tag(MailSecurity.startTls)
                Text(ShellStrings.text("None")).tag(MailSecurity.plain)
            }
        }
    }

    private func toggle() {
        open.toggle()
        if open { form = saved.map(MailAccountForm.init) ?? MailAccountForm() }
    }

    private func save() {
        if let problem = form.problem { shown = problem; return }
        saving = true
        Task {
            if await p2p.useMailAccount(form) { form.password = ""; open = false }
            saving = false
        }
    }

    private func stop() {
        Task { await p2p.stopUsingMailAccount(); open = false }
    }
}
