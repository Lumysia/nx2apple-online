import Foundation

public struct NextendoAccount: Equatable, Sendable {
    public var name: String
    public var pid: String
}

/// What went wrong last, for the launchers to say in the player's language.
public enum NextendoNotice: Equatable, Sendable {
    case noClientID, signedOut, cancelled, listener, expired, scope, network
    /// Nextendo answered with an error: its HTTP status and code.
    case http(String)
    /// The sign-in page said no, with its error.
    case refused(String)
    /// The account may not play online.
    case notAllowed(NextendoRefusal)

    init(_ error: Error) {
        switch error as? NextendoError {
        case .noClientID: self = .noClientID
        case .signedOut: self = .signedOut
        case .expired: self = .expired
        case .timedOut: self = .network
        case .cancelled: self = .cancelled
        case .listener: self = .listener
        case .http(let status, _) where status == 400 || status == 401: self = .expired
        case .http(403, _): self = .scope
        case .http(let status, let code): self = .http(code.map { "\(status) \($0)" } ?? String(status))
        case .refused(let why): self = .refused(why)
        case .notAllowed(let reason): self = .notAllowed(NextendoRefusal(rawValue: reason) ?? .unknown)
        case .badResponse: self = .http("?")
        case nil: self = .network
        }
    }
}

/// Why Nextendo does not let an account play online (GET /api/online-status).
public enum NextendoRefusal: String, Sendable {
    case unverified, discordUnlinked = "discord_unlinked", suspended, disabled, elsewhere, unknown
}

/// The player's Nextendo session: sign-in, sign-out, and the environment a game starts with when online play is on for it.
///
/// One per app (`shared`), as the session is the app's own: the Mac launcher, its game processes' launch and the iPhone shell all
/// go through it, and its defaults are the app's. Tests make their own with their own stores.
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
    let api: NextendoAPI
    private let store: NextendoTokenStore
    private let defaults: UserDefaults
    private var signIn: NextendoSignIn?
    private var access: (value: String, until: Date)?
    private var renewing: Task<String, Error>?
    /// The game token, Nextendo's network configuration and its yes to online play, until the token expires.
    private var ready: (env: [NextendoEnv: String], until: Date)?
    private var preparing: Task<[NextendoEnv: String], Error>?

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

    /// The client ID typed in the launcher, else the configured server's, else the one built in for Nextendo Network.
    public var clientID: String {
        let own = clientIDOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        return !own.isEmpty ? own : server.clientID ?? (server.isNextendo ? BakedClientID.value : "")
    }

    public var hasBakedClientID: Bool { server.clientID != nil || (server.isNextendo && !BakedClientID.value.isEmpty) }

    public var server: NextendoServer { api.config.server }

    public var signedIn: Bool { account != nil }

    public func signIn(doneTitle: String) async {
        guard !busy else { return }
        guard !clientID.isEmpty else { notice = .noClientID; return }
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
            keep(tokens.access)
            remember(try await api.gameToken(access: tokens.access))
        } catch NextendoError.cancelled {
            notice = nil
        } catch {
            notice = NextendoNotice(error)
        }
    }

    public func signOut() async {
        let refresh = store.load()
        forget()
        notice = nil
        if let refresh, !clientID.isEmpty { await api.revoke(refresh, clientID: clientID) }
    }

    /// The environment of a game that starts now: empty when online play is off for it, else DM_NEXTENDO=1 with the session's game
    /// token and Nextendo's network configuration. A start waits for Nextendo `launchDeadline` seconds at most: past it, or when the
    /// session cannot be made ready, the game starts offline and the notice says why. What was asked goes on and serves the next start.
    public func launchEnvironment(titleID: String) async -> [String: String] {
        guard games.isEnabled(titleID) else { return [:] }
        do {
            var env = try await readyEnvironment(within: api.config.launchDeadline)
            env[.enabled] = "1"
            if let aud = NextendoGames.audiences[NextendoGames.key(titleID)] { env[.audience] = aud }
            notice = nil
            return Dictionary(uniqueKeysWithValues: env.filter { !$0.value.isEmpty }.map { ($0.key.rawValue, $0.value) })
        } catch {
            notice = NextendoNotice(error)
            return [:]
        }
    }

    func readyEnvironment(within seconds: TimeInterval) async throws -> [NextendoEnv: String] {
        if let ready, ready.until > Date() { return ready.env }
        let task = preparing ?? Task { try await prepare() }
        preparing = task
        return try await withThrowingTaskGroup(of: [NextendoEnv: String]?.self) { group in
            group.addTask { try await task.value }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next(), let env = first else { throw NextendoError.timedOut }
            return env
        }
    }

    /// Asks Nextendo for a game token, the network configuration and whether the account may play online.
    private func prepare() async throws -> [NextendoEnv: String] {
        defer { preparing = nil }
        let access = try await accessToken()
        let token = try await api.gameToken(access: access)
        remember(token)
        let network = try await api.networkConfig(access: access)
        if let reason = try await api.onlineRefusal(gameToken: token.token) { throw NextendoError.notAllowed(reason) }
        let env: [NextendoEnv: String] = [.token: token.token, .pid: token.pid, .name: token.username, .server: network.serverHost ?? "",
                                          .nat: network.natHost ?? "", .authority: network.caPEM ?? ""]
        ready = (env, Date().addingTimeInterval(token.lifetime ?? api.config.gameTokenLife))
        return env
    }

    /// Runs an account route with a website access token, once more with a new one when Nextendo no longer takes it.
    public func authorized<T>(_ route: (String) async throws -> T) async throws -> T {
        do {
            return try await route(try await accessToken())
        } catch NextendoError.http(401, _) {
            access = nil
            return try await route(try await accessToken())
        }
    }

    /// The website access token, renewed with the refresh token when it is old. Nextendo hands out a new refresh token with each
    /// one and takes the old one back, so two renewals at once would sign the player out: a second caller waits for the first.
    func accessToken() async throws -> String {
        if let access, access.until > Date() { return access.value }
        if let renewing { return try await renewing.value }
        let renewal = Task { try await renew() }
        renewing = renewal
        defer { renewing = nil }
        return try await renewal.value
    }

    private func renew() async throws -> String {
        guard !clientID.isEmpty else { throw NextendoError.noClientID }
        guard let refresh = store.load() else { throw NextendoError.signedOut }
        let tokens: NextendoTokens
        do {
            tokens = try await api.refresh(refresh, clientID: clientID)
        } catch NextendoError.http(let status, _) where status == 400 || status == 401 {
            forget()
            throw NextendoError.expired
        }
        if let next = tokens.refresh { store.save(next) }
        keep(tokens.access)
        return tokens.access
    }

    private func keep(_ token: String) {
        access = (token, Date().addingTimeInterval(api.config.accessTokenLife))
    }

    private func remember(_ token: NextendoGameToken) {
        let next = NextendoAccount(name: token.username, pid: token.pid)
        defaults.set(["name": next.name, "pid": next.pid], forKey: Self.accountKey)
        account = next
    }

    private func forget() {
        store.save(nil)
        defaults.removeObject(forKey: Self.accountKey)
        account = nil
        access = nil
        ready = nil
    }
}
