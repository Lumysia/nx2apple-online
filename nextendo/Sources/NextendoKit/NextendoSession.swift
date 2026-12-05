import Foundation

public struct NextendoAccount: Equatable, Sendable {
    public var name: String
    public var pid: String
}

/// What went wrong last, as a key of `NextendoText` and the value it names.
public struct NextendoNotice: Equatable, Sendable {
    public var key: String
    public var value: String

    public init(_ key: String, _ value: String = "") {
        self.key = key
        self.value = value
    }

    init(_ error: Error) {
        switch error as? NextendoError {
        case .noClientID: self.init("error.noClientID")
        case .signedOut: self.init("error.signedOut")
        case .cancelled: self.init("error.cancelled")
        case .listener: self.init("error.listener")
        case .http(let status, let code) where status == 400 || status == 401: self.init("error.expired", code ?? String(status))
        case .http(403, _): self.init("error.scope")
        case .http(let status, let code): self.init("error.http", code.map { "\(status) \($0)" } ?? String(status))
        case .refused(let why): self.init("error.refused", why)
        case .notAllowed(let reason): self.init("reason." + reason)
        case .badResponse: self.init("error.http", "?")
        case nil: self.init("error.network")
        }
    }
}

/// The player's Nextendo session: sign-in, sign-out, and the environment a game starts with when online play is on for it.
@MainActor
public final class NextendoSession: ObservableObject {
    public static let shared = NextendoSession()
    public static let overrideKey = "nextendo.clientID"
    static let accountKey = "nextendo.account"

    @Published public private(set) var account: NextendoAccount?
    @Published public private(set) var busy = false
    @Published public var notice: NextendoNotice?
    @Published public var clientIDOverride: String {
        didSet { defaults.set(clientIDOverride.trimmingCharacters(in: .whitespacesAndNewlines), forKey: Self.overrideKey) }
    }

    public let games: NextendoGames
    private let api: NextendoAPI
    private let store: NextendoTokenStore
    private let defaults: UserDefaults
    private var gameToken: (value: NextendoGameToken, at: Date)?
    private var network: NextendoNetworkConfig?
    private var signIn: NextendoSignIn?

    public init(api: NextendoAPI = NextendoAPI(), store: NextendoTokenStore = NextendoStores.platformDefault(), defaults: UserDefaults = .standard) {
        self.api = api
        self.store = store
        self.defaults = defaults
        games = NextendoGames(defaults: defaults)
        clientIDOverride = defaults.string(forKey: Self.overrideKey) ?? ""
        if store.load() != nil, let saved = defaults.dictionary(forKey: Self.accountKey) as? [String: String] {
            account = NextendoAccount(name: saved["name"] ?? "", pid: saved["pid"] ?? "")
        }
    }

    public var clientID: String {
        let own = clientIDOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        return own.isEmpty ? BakedClientID.value : own
    }

    public var hasBakedClientID: Bool { !BakedClientID.value.isEmpty }

    public var signedIn: Bool { account != nil }

    public func signIn(doneTitle: String) async {
        guard !busy else { return }
        guard !clientID.isEmpty else { notice = NextendoNotice(NextendoError.noClientID); return }
        busy = true
        notice = nil
        defer { busy = false }
        let pkce = NextendoPKCE()
        let state = NextendoPKCE.randomVerifier()
        let flow = NextendoSignIn(config: api.config)
        signIn = flow
        defer { signIn = nil }
        do {
            let id = clientID
            let (code, redirect) = try await flow.run(state: state, doneTitle: doneTitle) { redirect in
                api.authorizeURL(clientID: id, redirect: redirect, challenge: pkce.challenge, state: state, scope: NextendoFeature.scope())
            }
            let tokens = try await api.exchange(code: code, verifier: pkce.verifier, redirect: redirect, clientID: id)
            guard let refresh = tokens.refresh else { throw NextendoError.badResponse }
            store.save(refresh)
            let token = try await api.gameToken(access: tokens.access)
            remember(token)
        } catch NextendoError.cancelled {
            notice = nil
        } catch {
            notice = NextendoNotice(error)
        }
    }

    public func signOut() async {
        let refresh = store.load()
        store.save(nil)
        defaults.removeObject(forKey: Self.accountKey)
        account = nil
        gameToken = nil
        network = nil
        notice = nil
        if let refresh, !clientID.isEmpty { await api.revoke(refresh, clientID: clientID) }
    }

    /// The environment of a game that starts now: empty when online play is off for it, else DM_NEXTENDO=1 with the
    /// session's game token and Nextendo's network configuration. A game whose session cannot be made ready still starts
    /// (with online play on and no token, so the server refuses only its online part) and the notice says why.
    public func launchEnvironment(titleID: String) async -> [String: String] {
        guard games.isEnabled(titleID) else { return [:] }
        var env = [NextendoEnv.enabled: "1"]
        if let aud = NextendoGames.audiences[NextendoGames.key(titleID)] { env[.audience] = aud }
        do {
            env.merge(try await readyEnvironment()) { $1 }
            notice = nil
        } catch {
            notice = NextendoNotice(error)
        }
        return Dictionary(uniqueKeysWithValues: env.filter { !$0.value.isEmpty }.map { ($0.key.rawValue, $0.value) })
    }

    func readyEnvironment() async throws -> [NextendoEnv: String] {
        guard !clientID.isEmpty else { throw NextendoError.noClientID }
        guard let refresh = store.load() else { throw NextendoError.signedOut }
        if gameToken == nil || Date().timeIntervalSince(gameToken!.at) > api.config.gameTokenLife || network == nil {
            let tokens: NextendoTokens
            do {
                tokens = try await api.refresh(refresh, clientID: clientID)
            } catch NextendoError.http(let status, let code) where status == 400 || status == 401 {
                store.save(nil)
                defaults.removeObject(forKey: Self.accountKey)
                account = nil
                throw NextendoError.http(status, code)
            }
            if let next = tokens.refresh { store.save(next) }
            remember(try await api.gameToken(access: tokens.access))
            network = try await api.networkConfig(access: tokens.access)
        }
        guard let token = gameToken?.value else { throw NextendoError.badResponse }
        if let reason = try? await api.onlineRefusal(gameToken: token.token) { throw NextendoError.notAllowed(reason) }
        return [.token: token.token, .pid: token.pid, .name: token.username, .server: network?.serverHost ?? "",
                .nat: network?.natHost ?? "", .authority: network?.caPEM ?? ""]
    }

    private func remember(_ token: NextendoGameToken) {
        gameToken = (token, Date())
        let next = NextendoAccount(name: token.username, pid: token.pid)
        defaults.set(["name": next.name, "pid": next.pid], forKey: Self.accountKey)
        account = next
    }
}
