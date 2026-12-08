import XCTest
@testable import ShellUI

@MainActor final class OnlineFocusTests: XCTestCase {
    private func target(_ id: String, x: CGFloat, y: CGFloat, hits: Counter? = nil) -> FocusTarget {
        FocusTarget(id: id, frame: CGRect(x: x, y: y, width: 100, height: 40), activate: { hits?.count += 1 })
    }

    private final class Counter { var count = 0 }

    func testTheOnlineScreensAreALayerOfTheirOwn() {
        XCTAssertEqual(FocusLayer.online.prefix, "onl.")
        XCTAssertTrue(FocusLayer.isLive("onl.friends.done", under: .online))
        XCTAssertFalse(FocusLayer.isLive("lib.tile.game", under: .online))
        XCTAssertFalse(FocusLayer.isLive("shs.close", under: .online))
        XCTAssertFalse(FocusLayer.isLive("onl.friends.done", under: nil), "the library cannot reach the screens over it")
        XCTAssertFalse(FocusLayer.isLive("onl.friends.done", under: .settings))
        XCTAssertTrue(FocusLayer.isLive("lib.tile.game", under: nil))
    }

    func testTheSheetOnTopOwnsTheDPad() {
        let scopes = OnlineFocusScopes()
        let friends = UUID(), group = UUID()
        scopes.open(friends, fallback: "onl.friends.done", back: {})
        scopes.update(friends, targets: [target("onl.friends.done", x: 0, y: 0), target("onl.friends.add", x: 0, y: 60)])
        XCTAssertTrue(scopes.isOpen)
        XCTAssertEqual(scopes.fallback, "onl.friends.done")
        XCTAssertEqual(scopes.targets.map(\.id), ["onl.friends.done", "onl.friends.add"])

        scopes.open(group, fallback: "onl.group.cancel", back: {})
        scopes.update(group, targets: [target("onl.group.cancel", x: 0, y: 0), target("onl.group.create", x: 120, y: 0)])
        XCTAssertEqual(scopes.fallback, "onl.group.cancel")
        XCTAssertEqual(scopes.targets.map(\.id), ["onl.group.cancel", "onl.group.create"])
        XCTAssertEqual(FocusNavigation.next(from: "onl.group.cancel", action: .right, targets: scopes.targets), "onl.group.create")

        scopes.close(group)
        XCTAssertEqual(scopes.targets.map(\.id), ["onl.friends.done", "onl.friends.add"])
        XCTAssertEqual(FocusNavigation.next(from: "onl.friends.done", action: .down, targets: scopes.targets), "onl.friends.add")

        scopes.close(friends)
        XCTAssertFalse(scopes.isOpen)
        XCTAssertTrue(scopes.targets.isEmpty)
        XCTAssertNil(scopes.fallback)
    }

    func testBackClosesTheSheetOnTopOnly() {
        let scopes = OnlineFocusScopes()
        var closed: [String] = []
        let friends = UUID(), group = UUID()
        XCTAssertFalse(scopes.back(), "nothing open: the caller closes the sheets itself")
        scopes.open(friends, fallback: "onl.friends.done", back: { closed.append("friends") })
        scopes.open(group, fallback: "onl.group.cancel", back: { closed.append("group") })

        XCTAssertTrue(scopes.back())

        XCTAssertEqual(closed, ["group"])
    }

    func testAPressActivatesTheFocusedTarget() {
        let scopes = OnlineFocusScopes()
        let hits = Counter()
        let owner = UUID()
        scopes.open(owner, fallback: "onl.profile.done", back: {})
        scopes.update(owner, targets: [target("onl.profile.done", x: 0, y: 0, hits: hits), target("onl.profile.rename", x: 0, y: 60)])

        scopes.targets.first { $0.id == "onl.profile.done" }?.activate()

        XCTAssertEqual(hits.count, 1)
    }

    func testAScopeOpenedAgainKeepsItsPlaceAndItsTargets() {
        let scopes = OnlineFocusScopes()
        let first = UUID(), second = UUID()
        scopes.open(first, fallback: "onl.a", back: {})
        scopes.open(second, fallback: "onl.b", back: {})
        scopes.update(first, targets: [target("onl.a", x: 0, y: 0)])
        scopes.open(first, fallback: "onl.a2", back: {})

        XCTAssertEqual(scopes.fallback, "onl.b")
        scopes.close(second)
        XCTAssertEqual(scopes.fallback, "onl.a2")
        XCTAssertEqual(scopes.targets.map(\.id), ["onl.a"])
    }

    func testEveryTargetOfTheOnlineScreensIsInTheirLayer() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/ShellUI")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" && ($0.lastPathComponent.hasPrefix("Online") || $0.lastPathComponent == "AvatarChooserView.swift") }
        let pattern = try Regex(#"shellTarget\("([^"\\]*)"#)
        var seen = 0
        for file in files where file.lastPathComponent != "OnlineSections.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in text.matches(of: pattern) {
                guard let literal = match.output[1].substring.map(String.init) else { continue }
                seen += 1
                XCTAssertTrue(literal.hasPrefix(FocusLayer.online.prefix), "\(file.lastPathComponent): \"\(literal)\"")
            }
        }
        XCTAssertGreaterThan(seen, 30)
    }
}
