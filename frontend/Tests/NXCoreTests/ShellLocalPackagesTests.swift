import Foundation
import XCTest
@testable import NXCore

/// The shell project as the launcher assembles it (ShellInstall.refreshProjectLinks: `<root>/project/frontend-ios` links to the
/// package the launcher carries) must resolve its package graph offline, local dependencies of local dependencies included.
final class ShellLocalPackagesTests: XCTestCase {
    private var temp: URL!
    private let fm = FileManager.default

    override func setUpWithError() throws {
        temp = fm.temporaryDirectory.appendingPathComponent("shell-local-packages-\(UUID().uuidString)")
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? fm.removeItem(at: temp) }

    private func package(_ path: String, name: String, dependency: String?) throws {
        let dir = temp.appendingPathComponent(path)
        try fm.createDirectory(at: dir.appendingPathComponent("Sources/\(name)"), withIntermediateDirectories: true)
        try "public let \(name.lowercased()) = 1\n".write(to: dir.appendingPathComponent("Sources/\(name)/\(name).swift"), atomically: true, encoding: .utf8)
        let deps = dependency.map { "[.package(path: \"\($0)\")]" } ?? "[]"
        try """
        // swift-tools-version:5.9
        import PackageDescription
        let package = Package(name: "\(name)", products: [.library(name: "\(name)", targets: ["\(name)"])],
                              dependencies: \(deps), targets: [.target(name: "\(name)")])
        """.write(to: dir.appendingPathComponent("Package.swift"), atomically: true, encoding: .utf8)
    }

    /// Resources/frontend-ios -> ../online -> ../burrow/apple, as the launcher's Contents/Resources holds them.
    private func resources() throws -> String {
        try package("Resources/frontend-ios", name: "ShellUI", dependency: "../online")
        try package("Resources/online", name: "OnlineKit", dependency: "../burrow/apple")
        try package("Resources/burrow/apple", name: "BurrowKit", dependency: nil)
        try fm.createDirectory(at: temp.appendingPathComponent("Resources/frontend-ios/Shell/App"), withIntermediateDirectories: true)
        return temp.appendingPathComponent("Resources").path
    }

    func testTheSiblingsAreEveryLocalDependencyOutsideThePackage() throws {
        let res = try resources()
        XCTAssertEqual(ShellLocalPackages.siblings(of: res + "/frontend-ios"), ["online", "burrow"])
        XCTAssertEqual(ShellLocalPackages.localPaths(in: #"dependencies: [.package(path: "../a"), .package(name: "b", path: "../b/c"), .package(url: "x", from: "1.0.0")]"#),
                       ["../a", "../b/c"])
    }

    func testTheAssembledShellProjectResolvesItsPackagesOffline() throws {
        let res = try resources()
        let root = temp.appendingPathComponent("shell").path
        let project = ShellInstall.projectFolder(root: root)
        try fm.createDirectory(atPath: project + "/" + ShellInstall.projectName, withIntermediateDirectories: true)
        try "path = \"\(res)/frontend-ios\";\n".write(toFile: project + "/" + ShellInstall.projectName + "/project.pbxproj", atomically: true, encoding: .utf8)

        ShellInstall.refreshProjectLinks(root: root, resources: res, repo: "")

        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: project + "/frontend-ios"), res + "/frontend-ios")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: project + "/online"), res + "/online")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: project + "/burrow"), res + "/burrow")
        XCTAssertTrue(fm.fileExists(atPath: project + "/burrow/apple/Package.swift"))

        try resolve(project)
    }

    func testALinkToAPackageNoLongerCarriedGoes() throws {
        let res = try resources()
        let root = temp.appendingPathComponent("shell").path
        let project = ShellInstall.projectFolder(root: root)
        try fm.createDirectory(atPath: project, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: project + "/oldkit", withDestinationPath: res + "/oldkit")
        try fm.createSymbolicLink(atPath: project + "/elsewhere", withDestinationPath: temp.appendingPathComponent("gone").path)

        ShellLocalPackages.link(project: project, package: res + "/frontend-ios")

        XCTAssertNil(try? fm.destinationOfSymbolicLink(atPath: project + "/oldkit"))
        XCTAssertNotNil(try? fm.destinationOfSymbolicLink(atPath: project + "/elsewhere"), "only links into the launcher's resources")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: project + "/online"), res + "/online")
    }

    /// The install gate: a built app's Contents/Resources (a copy, named by NX2APPLE_GATE_RESOURCES) assembled as the launcher
    /// does must resolve, so a package the app forgot to carry stops the install instead of the player's iPhone build.
    func testTheBuiltAppsResourcesResolve() throws {
        guard let res = ProcessInfo.processInfo.environment["NX2APPLE_GATE_RESOURCES"] else { throw XCTSkip("no built app given") }
        let root = temp.appendingPathComponent("shell").path
        let project = ShellInstall.projectFolder(root: root)
        try fm.createDirectory(atPath: project + "/" + ShellInstall.projectName, withIntermediateDirectories: true)
        try "path = \"\(res)/frontend-ios\";\n".write(toFile: project + "/" + ShellInstall.projectName + "/project.pbxproj", atomically: true, encoding: .utf8)
        ShellInstall.refreshProjectLinks(root: root, resources: res, repo: "")
        try resolve(project)
        // Resolving does not open binary targets: each one the iPhone build links must be there with its device slice.
        let re = try NSRegularExpression(pattern: #"\.binaryTarget\(\s*name:\s*"[^"]+"\s*,\s*path:\s*"([^"]+)""#)
        var binaries = 0
        for top in ["frontend-ios"] + ShellLocalPackages.siblings(of: res + "/frontend-ios") {
            let files = fm.enumerator(atPath: res + "/" + top)
            while let file = files?.nextObject() as? String {
                guard (file as NSString).lastPathComponent == "Package.swift" else { continue }
                let dir = ((res + "/" + top + "/" + file) as NSString).deletingLastPathComponent
                let text = try String(contentsOfFile: dir + "/Package.swift", encoding: .utf8)
                for match in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                    guard let range = Range(match.range(at: 1), in: text) else { continue }
                    binaries += 1
                    XCTAssertTrue(fm.fileExists(atPath: dir + "/" + text[range] + "/ios-arm64"), "\(dir)/\(text[range]) has no ios-arm64 slice")
                }
            }
        }
        XCTAssertGreaterThan(binaries, 0, "the shell's packages link Burrow's and the room server's frameworks")
    }

    /// SwiftPM resolves the linked package's ../ paths next to the link, as Xcode does for the project.
    private func resolve(_ project: String) throws {
        let swift = "/usr/bin/swift"
        guard fm.isExecutableFile(atPath: swift) else { throw XCTSkip("no swift toolchain") }
        let run = Process()
        run.executableURL = URL(fileURLWithPath: swift)
        run.arguments = ["package", "--package-path", project + "/frontend-ios", "--scratch-path", temp.appendingPathComponent("scratch").path, "resolve"]
        run.environment = ProcessInfo.processInfo.environment.merging(["SWIFTPM_NO_NETWORK": "1"]) { _, new in new }
        let out = Pipe()
        run.standardOutput = out; run.standardError = out
        try run.run(); run.waitUntilExit()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        XCTAssertEqual(run.terminationStatus, 0, text)
    }
}
