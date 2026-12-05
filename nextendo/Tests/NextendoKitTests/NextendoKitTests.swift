import Foundation
import XCTest
@testable import NextendoKit

final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var routes: [String: (Int, String)] = [:]
    nonisolated(unsafe) static var seen: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.seen.append(request)
        let key = "\(request.httpMethod ?? "GET") \(request.url?.path ?? "")"
        let (status, body) = Self.routes[key] ?? (404, "{}")
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

final class MemoryStore: NextendoTokenStore, @unchecked Sendable {
    var token: String?
    init(_ token: String?) { self.token = token }
    func load() -> String? { token }
    func save(_ token: String?) { self.token = token }
}

final class NextendoKitTests: XCTestCase {
    func testEveryLanguageHasEveryText() {
        let keys = Set(NextendoText.table["en"]!.keys)
        for lang in NextendoText.languages {
            XCTAssertEqual(Set(NextendoText.table[lang].map { Array($0.keys) } ?? []), keys, lang)
            for (key, text) in NextendoText.table[lang] ?? [:] {
                XCTAssertFalse(text.contains(";") || text.contains("；"), "\(lang) \(key)")
                XCTAssertEqual(text.contains("%@"), NextendoText.table["en"]![key]!.contains("%@"), "\(lang) \(key)")
            }
        }
        XCTAssertEqual(NextendoText.string("signIn", "xx"), "Sign in")
    }

    func testTheScopeIsTheImplementedFeatures() {
        XCTAssertEqual(NextendoFeature.scope(), NextendoFeature.implemented.flatMap(\.scopes).joined(separator: " "))
        XCTAssertTrue(NextendoFeature.scope().contains("game.matchmaking"))
    }

    func testTheChallengeIsTheVerifiersSHA256InBase64URL() {
        XCTAssertEqual(NextendoPKCE(verifier: "dBjftJeZ4CVP-mJ92K9rkBf8sMl2CIYKX8u55yMEs3k").challenge, "ejyKn3iyUJ-KgtDwUcsC8_ugADN9MDy92GY3rZqoeCE")
        XCTAssertGreaterThanOrEqual(NextendoPKCE.randomVerifier().count, 43)
    }

    func testTheLoopbackCallback() {
        let ok = LoopbackCallback(request: "GET /callback?code=abc&state=s1 HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n", path: "/callback")
        XCTAssertEqual(ok?.code, "abc")
        XCTAssertEqual(ok?.state, "s1")
        XCTAssertEqual(LoopbackCallback(request: "GET /callback?error=access_denied&state=s1 HTTP/1.1\r\n\r\n", path: "/callback")?.error, "access_denied")
        XCTAssertNil(LoopbackCallback(request: "GET /favicon.ico HTTP/1.1\r\n\r\n", path: "/callback"))
    }

    func testTheAuthorizeAddress() {
        let url = NextendoAPI().authorizeURL(clientID: "nxc_1", redirect: "http://127.0.0.1:5000/callback", challenge: "c", state: "s", scope: "game.matchmaking")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(url.host, "nextendo.network")
        XCTAssertEqual(url.path, "/api/oauth/authorize")
        XCTAssertEqual(items.first { $0.name == "redirect_uri" }?.value, "http://127.0.0.1:5000/callback")
        XCTAssertEqual(items.first { $0.name == "code_challenge_method" }?.value, "S256")
    }

    func testFormBodyEncodesReservedCharacters() {
        XCTAssertEqual(String(data: NextendoAPI.formBody(["b": "a+b c", "a": "x/y="]), encoding: .utf8), "a=x%2Fy%3D&b=a%2Bb%20c")
    }

    func testGamesAreKeptByTitleID() {
        let defaults = UserDefaults(suiteName: "nextendo.tests.\(UUID().uuidString)")!
        let games = NextendoGames(defaults: defaults)
        games.set("0400c3f00006e000", true)
        XCTAssertTrue(games.isEnabled("0400C3F00006E000"))
        games.set("0400C3F00006E000", false)
        XCTAssertFalse(games.isEnabled("0400c3f00006e000"))
    }

    func testTheFileStoreIsPrivate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = NextendoFileTokenStore(url: dir.appendingPathComponent("s/token"))
        store.save("r1")
        store.save("r2")
        XCTAssertEqual(store.load(), "r2")
        let mode = try FileManager.default.attributesOfItem(atPath: store.url.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
        store.save(nil)
        XCTAssertNil(store.load())
        try? FileManager.default.removeItem(at: dir)
    }

    @MainActor
    func testAGameStartsWithTheSessionWhenOnlinePlayIsOn() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        StubProtocol.seen = []
        StubProtocol.routes = [
            "POST /api/oauth/token": (200, #"{"access_token":"a1","refresh_token":"r2"}"#),
            "POST /api/nex-token": (200, #"{"nex_token":"nx2.abc","pid":1234,"username":"lia"}"#),
            "GET /api/developers/network-config": (200, #"{"server_host":"nex.example","nat_host":"nat.example","ca_pem":"-----BEGIN CERTIFICATE-----\nAA==\n-----END CERTIFICATE-----\n"}"#),
            "GET /api/online-status": (200, #"{"allow":true}"#)
        ]
        let defaults = UserDefaults(suiteName: "nextendo.tests.\(UUID().uuidString)")!
        let store = MemoryStore("r1")
        let session = NextendoSession(api: NextendoAPI(session: URLSession(configuration: config)), store: store, defaults: defaults)
        session.clientIDOverride = "nxc_test"
        let off = await session.launchEnvironment(titleID: "0400C3F00006E000")
        XCTAssertEqual(off, [:])
        session.games.set("0400C3F00006E000", true)
        let env = await session.launchEnvironment(titleID: "0400C3F00006E000")
        XCTAssertEqual(env["DM_NEXTENDO"], "1")
        XCTAssertEqual(env["DM_NEXTENDO_TOKEN"], "nx2.abc")
        XCTAssertEqual(env["DM_NEXTENDO_PID"], "1234")
        XCTAssertEqual(env["DM_NEXTENDO_NAME"], "lia")
        XCTAssertEqual(env["DM_NEXTENDO_SERVER"], "nex.example")
        XCTAssertEqual(env["DM_NEXTENDO_NAT"], "nat.example")
        XCTAssertEqual(env["DM_NEXTENDO_AUD"], "ed9e2f05d286f7b8")
        XCTAssertNotNil(env["DM_NEXTENDO_CA"])
        XCTAssertEqual(store.token, "r2")
        XCTAssertEqual(session.account?.name, "lia")
        XCTAssertNil(session.notice)
        let token = StubProtocol.seen.first { $0.url?.path == "/api/oauth/token" }
        XCTAssertEqual(token?.value(forHTTPHeaderField: "Content-Type"), "application/x-www-form-urlencoded")
    }

    @MainActor
    func testAnExpiredSignInSignsOutAndStillStartsTheGame() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        StubProtocol.routes = ["POST /api/oauth/token": (400, #"{"error":"invalid_grant"}"#)]
        let defaults = UserDefaults(suiteName: "nextendo.tests.\(UUID().uuidString)")!
        let store = MemoryStore("r1")
        let session = NextendoSession(api: NextendoAPI(session: URLSession(configuration: config)), store: store, defaults: defaults)
        session.clientIDOverride = "nxc_test"
        session.games.set("0100000000010000", true)
        let env = await session.launchEnvironment(titleID: "0100000000010000")
        XCTAssertEqual(env, ["DM_NEXTENDO": "1"])
        XCTAssertNil(store.token)
        XCTAssertFalse(session.signedIn)
        XCTAssertEqual(session.notice?.key, "error.expired")
    }

    @MainActor
    func testARefusedAccountSaysWhy() async {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        StubProtocol.routes = [
            "POST /api/oauth/token": (200, #"{"access_token":"a1"}"#),
            "POST /api/nex-token": (200, #"{"nex_token":"nx2.abc","pid":"1","username":"lia"}"#),
            "GET /api/developers/network-config": (200, #"{}"#),
            "GET /api/online-status": (200, #"{"allow":false,"reason":"discord_unlinked"}"#)
        ]
        let defaults = UserDefaults(suiteName: "nextendo.tests.\(UUID().uuidString)")!
        let session = NextendoSession(api: NextendoAPI(session: URLSession(configuration: config)), store: MemoryStore("r1"), defaults: defaults)
        session.clientIDOverride = "nxc_test"
        session.games.set("0100000000010000", true)
        _ = await session.launchEnvironment(titleID: "0100000000010000")
        XCTAssertEqual(session.notice, NextendoNotice("reason.discord_unlinked"))
        XCTAssertFalse(NextendoText.notice(session.notice!, "en").isEmpty)
    }
}
