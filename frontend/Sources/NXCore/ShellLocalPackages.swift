import Foundation

/// The shell project reaches the frontend-ios package through the `<project>/frontend-ios` link (ShellExport.refreshProjectLinks),
/// and SwiftPM resolves that package's local dependencies (`.package(path: "../online")`, and online's `../burrow/apple`) next
/// to the link, not next to the real folder. This puts a link beside it for every such sibling, pointing at the sibling of the real
/// package (the launcher's Contents/Resources or the checkout), so the package graph resolves offline from what the launcher carries.
package enum ShellLocalPackages {
    /// The top folder of each `../<name>` local dependency of the package at `package`, following local dependencies inside the
    /// package's own folder tree (`../online` -> online's `../burrow/apple` -> `burrow`).
    package static func siblings(of package: String, fm: FileManager = .default) -> [String] {
        let parent = (package as NSString).deletingLastPathComponent
        var found: [String] = [], queue = [package]
        while let next = queue.popLast() {
            guard let text = try? String(contentsOfFile: next + "/Package.swift", encoding: .utf8) else { continue }
            for path in localPaths(in: text) {
                let target = ((next as NSString).appendingPathComponent(path) as NSString).standardizingPath
                guard target.hasPrefix(parent + "/") else { continue }
                let top = String(target.dropFirst(parent.count + 1).split(separator: "/").first ?? "")
                guard !top.isEmpty, top != (package as NSString).lastPathComponent, !found.contains(top) else { continue }
                found.append(top)
                queue.append(target)
            }
        }
        return found
    }

    /// The `path:` of every `.package(path: "...")` in a manifest.
    package static func localPaths(in manifest: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #"\.package\(\s*(?:name:\s*"[^"]*"\s*,\s*)?path:\s*"([^"]+)""#) else { return [] }
        return re.matches(in: manifest, range: NSRange(manifest.startIndex..., in: manifest)).compactMap {
            Range($0.range(at: 1), in: manifest).map { String(manifest[$0]) }
        }
    }

    /// Links `<project>/<name>` to `<package>/../<name>` for each sibling; a link that points elsewhere is replaced, a real folder is left alone.
    /// A link to a package the launcher no longer carries (renamed or removed) goes.
    package static func link(project: String, package: String?, fm: FileManager = .default) {
        guard let package else { return }
        let parent = (package as NSString).deletingLastPathComponent
        for name in (try? fm.contentsOfDirectory(atPath: project)) ?? [] {
            let link = project + "/" + name
            guard let target = try? fm.destinationOfSymbolicLink(atPath: link), !fm.fileExists(atPath: link),
                  (target as NSString).deletingLastPathComponent == parent else { continue }
            try? fm.removeItem(atPath: link)
        }
        for name in siblings(of: package, fm: fm) {
            let link = project + "/" + name, target = parent + "/" + name
            guard fm.fileExists(atPath: target) else { continue }
            let attrs = try? fm.attributesOfItem(atPath: link)
            let isSymlink = (attrs?[.type] as? FileAttributeType) == .typeSymbolicLink
            guard isSymlink || attrs == nil, (try? fm.destinationOfSymbolicLink(atPath: link)) != target else { continue }
            if isSymlink { try? fm.removeItem(atPath: link) }
            try? fm.createSymbolicLink(atPath: link, withDestinationPath: target)
        }
    }
}
