import Foundation

/// The server the online features talk to: Nextendo Network unless the player names another one that speaks its API, in
/// `online-server.json` in the app's folder (NextendoStores.appFolder): `{"name": "…", "api": "https://…/api", "client_id": "…"}`.
/// Everything else (the game servers, the NAT server, the certificate authority) comes from that server's network configuration.
public struct NextendoServer: Equatable, Sendable, Decodable {
    public static let fileName = "online-server.json"
    public static let nextendo = NextendoServer(name: "Nextendo Network", api: URL(string: "https://nextendo.network/api")!, clientID: nil)

    public var name: String
    /// The API's base address, the one with oauth/authorize under it.
    public var api: URL
    /// The client ID of this app's registration with the server. Nextendo's is built into the app.
    public var clientID: String?

    public init(name: String, api: URL, clientID: String?) {
        self.name = name
        self.api = api
        self.clientID = clientID
    }

    private enum Keys: String, CodingKey { case name, api, clientID = "client_id" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        api = try c.decode(URL.self, forKey: .api)
        guard ["https", "http"].contains(api.scheme) else { throw DecodingError.dataCorruptedError(forKey: .api, in: c, debugDescription: "not a web address") }
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? api.host ?? api.absoluteString
        clientID = try c.decodeIfPresent(String.self, forKey: .clientID).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The server `online-server.json` in `folder` names, else Nextendo Network. A file that does not read as one is ignored.
    public static func configured(in folder: URL = NextendoStores.appFolder()) -> NextendoServer {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(fileName)),
              let server = try? JSONDecoder().decode(NextendoServer.self, from: data) else { return .nextendo }
        return server
    }

    public var isNextendo: Bool { api == Self.nextendo.api }
}

public struct NextendoConfig: Sendable {
    public var server: NextendoServer
    public var base: URL { server.api }
    public var redirectHost: String
    public var redirectPath: String
    public var requestTimeout: TimeInterval
    /// How long a game token is kept when Nextendo does not say (expires_in).
    public var gameTokenLife: TimeInterval
    /// An access token lives an hour: the session renews it a little before.
    public var accessTokenLife: TimeInterval
    /// How long a game's start waits for Nextendo before it starts offline.
    public var launchDeadline: TimeInterval

    public static let standard = NextendoConfig(server: .nextendo, redirectHost: "127.0.0.1", redirectPath: "/callback",
                                                requestTimeout: 20, gameTokenLife: 3600, accessTokenLife: 50 * 60, launchDeadline: 8)

    /// The standard settings with the server the player configured.
    public static func configured() -> NextendoConfig {
        var config = standard
        config.server = .configured()
        return config
    }

    func redirect(port: UInt16) -> String { "http://\(redirectHost):\(port)\(redirectPath)" }
}

enum NextendoEndpoint: String {
    case authorize = "oauth/authorize"
    case token = "oauth/token"
    case revoke = "oauth/revoke"
    case gameToken = "nex-token"
    case networkConfig = "developers/network-config"
    case onlineStatus = "online-status"
}

/// The environment a game reads online play from (the engine patch's DM_NEXTENDO switches).
public enum NextendoEnv: String, CaseIterable, Sendable {
    case enabled = "DM_NEXTENDO"
    case token = "DM_NEXTENDO_TOKEN"
    case pid = "DM_NEXTENDO_PID"
    case name = "DM_NEXTENDO_NAME"
    case server = "DM_NEXTENDO_SERVER"
    case nat = "DM_NEXTENDO_NAT"
    case authority = "DM_NEXTENDO_CA"
    case audience = "DM_NEXTENDO_AUD"
}
