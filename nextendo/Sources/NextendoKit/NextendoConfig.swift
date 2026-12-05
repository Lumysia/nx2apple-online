import Foundation

public struct NextendoConfig: Sendable {
    public var base: URL
    public var redirectHost: String
    public var redirectPath: String
    public var requestTimeout: TimeInterval
    /// How long a game token is kept when Nextendo does not say (expires_in).
    public var gameTokenLife: TimeInterval
    /// An access token lives an hour: the session renews it a little before.
    public var accessTokenLife: TimeInterval
    /// How long a game's start waits for Nextendo before it starts offline.
    public var launchDeadline: TimeInterval

    public static let standard = NextendoConfig(base: URL(string: "https://nextendo.network/api")!, redirectHost: "127.0.0.1",
                                                redirectPath: "/callback", requestTimeout: 20, gameTokenLife: 3600,
                                                accessTokenLife: 50 * 60, launchDeadline: 8)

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
