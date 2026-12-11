import SwiftUI
import NXCore
import NXLauncher
import NXModel
import BurrowKit
import BurrowModel
import OnlineKit

/// The player's own IMAP/SMTP account for email delivery, used instead of the chatmail servers while it is set.
struct MailAccountRows: View {
    @ObservedObject var p2p: P2PFriends
    @EnvironmentObject private var loc: Localizer
    @State private var open = false
    @State private var form = MailAccountForm()
    @State private var saving = false
    @State private var stopping = false
    @State private var shown: MailAccountForm.Problem?

    private var saved: MailAccount? { p2p.mail?.account }

    var body: some View {
        CardDisclosure(loc.t("online.mail.ownAccount"), detail: saved.map { String(format: loc.t("online.mail.ownAccountUsed"), $0.address) } ?? loc.t("online.mail.ownAccountNote"),
                          isOpen: open, toggle: toggle)
        if open {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                field("online.mail.address", "me@example.org", $form.address, problem: .address, onLeave: { form.suggestServers() })
                field("online.mail.login", loc.t("online.mail.loginPlaceholder"), $form.login)
                VStack(alignment: .leading, spacing: DS.Space.xxs) {
                    OnlineField(placeholder: loc.t("online.mail.password"), text: $form.password, label: loc.t("online.mail.password"), secure: true)
                    if form.keepsSavedPassword {
                        Text(loc.t("online.mail.passwordKept")).font(DS.Font.footnote).foregroundStyle(DS.Color.textTertiary)
                    }
                }
                server("IMAP", host: $form.imapHost, port: $form.imapPort, security: $form.imapSecurity, problems: (.imapHost, .imapPort))
                server("SMTP", host: $form.smtpHost, port: $form.smtpPort, security: $form.smtpSecurity, problems: (.smtpHost, .smtpPort))
                if let shown { DSRowMessageView(.warning(loc.t(Self.key(shown)))) }
                if stopping {
                    DSRowMessageView(.warning(loc.t("online.mail.stopAsk")))
                    DSSheetConfirmButtons(cancelTitle: loc.t("online.friends.cancel"), confirmTitle: loc.t("online.mail.stopAccount"),
                                          role: .destructive, scope: "main", cancel: { stopping = false }, confirm: stop)
                } else {
                    HStack(spacing: DS.Space.s) {
                        if saved != nil {
                            Button(loc.t("online.mail.stopAccount")) { stopping = true }
                                .buttonStyle(DSDestructiveButtonStyle())
                                .padTarget("online.mail.stopAccount", scope: "main") { stopping = true }
                        }
                        Spacer(minLength: DS.Space.s)
                        if saving { ProgressView().controlSize(.small) }
                        Button(action: save) { Text(loc.t("online.mail.saveAccount")).font(DS.Font.bodyStrong).padding(.horizontal, DS.Space.m) }
                            .buttonStyle(DSPrimaryButtonStyle())
                            .disabled(saving || p2p.mail == nil)
                            .padTarget("online.mail.saveAccount", scope: "main", enabled: !saving && p2p.mail != nil, activate: save)
                    }
                }
            }
            .padding(.horizontal, DS.Space.m).padding(.vertical, DS.Space.s)
            .onChange(of: form) { _ in shown = nil }
        }
    }

    static func key(_ problem: MailAccountForm.Problem) -> String {
        switch problem {
        case .address: "online.mail.badAddress"
        case .imapHost, .smtpHost: "online.mail.badHost"
        case .imapPort, .smtpPort: "online.mail.badPort"
        case .password: "online.mail.needsPassword"
        }
    }

    private func field(_ label: String, _ placeholder: String, _ text: Binding<String>, problem: MailAccountForm.Problem? = nil,
                       onLeave: @escaping () -> Void = {}) -> some View {
        OnlineField(placeholder: placeholder, text: text, label: loc.t(label), onLeave: onLeave)
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(problem != nil && shown == problem ? DS.Color.statusError : .clear))
    }

    private func server(_ name: String, host: Binding<String>, port: Binding<String>, security: Binding<MailSecurity>,
                        problems: (MailAccountForm.Problem, MailAccountForm.Problem)) -> some View {
        HStack(spacing: DS.Space.s) {
            Text(name).font(DS.Font.callout.weight(.semibold)).foregroundStyle(DS.Color.textSecondary).frame(width: 44, alignment: .leading)
            field("online.mail.host", "mail.example.org", host, problem: problems.0)
            field("online.mail.port", "993", port, problem: problems.1).frame(width: 72)
            Picker(String(format: loc.t("online.mail.security"), name), selection: security) {
                Text("TLS").tag(MailSecurity.tls)
                Text("STARTTLS").tag(MailSecurity.startTls)
                Text(loc.t("online.mail.noSecurity")).tag(MailSecurity.plain)
            }
            .labelsHidden().frame(width: 120)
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
        stopping = false
        Task { await p2p.stopUsingMailAccount(); open = false }
    }
}
