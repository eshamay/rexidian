import Foundation

/// Where a clicked link should go.
public enum LinkTarget: Equatable, Sendable {
    /// A web or mail link, opened in the browser on the user's device (`rex open`).
    case external(URL)
    /// Another Markdown note, opened in the viewer, optionally at a heading.
    case note(URL, fragment: String?)
    /// A non-Markdown file (image, PDF, ...), opened on the user's device.
    case file(URL)
    /// A heading in the current note.
    case fragment(String)
    /// A wikilink or path that names no existing file.
    case unresolved(String)
    /// Something that shouldn't be followed (javascript:, data:, unknown schemes).
    case ignored
}

/// Resolves link hrefs the way Obsidian does for a note on disk.
///
/// Wikilinks (`internal`) name a note: it's looked up next to the current
/// note, then from the vault root (the nearest folder holding `.obsidian`),
/// then by file name anywhere in the vault. Other hrefs are URLs or paths
/// relative to the current note.
public struct LinkResolver {
    public let currentFile: URL
    public let vaultRoot: URL?
    private let fileExists: (URL) -> Bool
    private let allNotes: () -> [URL]

    public init(currentFile: URL,
                vaultRoot: URL? = nil,
                fileExists: @escaping (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) },
                allNotes: (() -> [URL])? = nil) {
        self.currentFile = currentFile
        let root = vaultRoot ?? Self.findVaultRoot(from: currentFile.deletingLastPathComponent())
        self.vaultRoot = root
        self.fileExists = fileExists
        let scope = root ?? currentFile.deletingLastPathComponent()
        self.allNotes = allNotes ?? { Self.listFiles(under: scope) }
    }

    public static let allowedSchemes: Set<String> = ["http", "https", "mailto"]

    public func resolve(href rawHref: String, internal isInternal: Bool) -> LinkTarget {
        let href = rawHref.trimmingCharacters(in: .whitespaces)
        guard !href.isEmpty else { return .ignored }
        if isInternal { return resolveWikilink(href) }
        if href.hasPrefix("#") { return .fragment(decode(String(href.dropFirst()))) }
        if let scheme = Self.scheme(of: href) {
            if Self.allowedSchemes.contains(scheme), let url = URL(string: href) { return .external(url) }
            if scheme == "file", let url = URL(string: href) { return target(forFile: url, fragment: nil, name: href) }
            return .ignored
        }
        // A relative path, possibly with a #heading.
        let (path, fragment) = split(href)
        let url = URL(fileURLWithPath: decode(path), relativeTo: currentFile.deletingLastPathComponent())
            .standardizedFileURL
        return target(forFile: url, fragment: fragment, name: path)
    }

    private func resolveWikilink(_ href: String) -> LinkTarget {
        let (name, fragment) = split(href)
        if name.isEmpty { return fragment.map { .fragment($0) } ?? .ignored }
        let dir = currentFile.deletingLastPathComponent()
        let hasExtension = !(name as NSString).pathExtension.isEmpty
        let fileName = hasExtension ? name : name + ".md"
        var candidates = [dir.appendingPathComponent(fileName)]
        if let vaultRoot { candidates.append(vaultRoot.appendingPathComponent(fileName)) }
        for candidate in candidates where fileExists(candidate.standardizedFileURL) {
            return target(forFile: candidate.standardizedFileURL, fragment: fragment, name: name)
        }
        // By file name anywhere in the vault, ignoring case, like Obsidian.
        let wanted = (fileName as NSString).lastPathComponent.lowercased()
        let subpath = fileName.lowercased()
        let matches = allNotes().filter { $0.lastPathComponent.lowercased() == wanted }
        if let best = matches.first(where: { $0.path.lowercased().hasSuffix("/" + subpath) }) ?? matches.first {
            return target(forFile: best, fragment: fragment, name: name)
        }
        return .unresolved(name)
    }

    private func target(forFile url: URL, fragment: String?, name: String) -> LinkTarget {
        guard fileExists(url) else { return .unresolved(name) }
        let ext = url.pathExtension.lowercased()
        return ext == "md" || ext == "markdown" ? .note(url, fragment: fragment) : .file(url)
    }

    private func split(_ s: String) -> (String, String?) {
        guard let hash = s.firstIndex(of: "#") else { return (s, nil) }
        let fragment = String(s[s.index(after: hash)...])
        return (String(s[..<hash]), fragment.isEmpty ? nil : decode(fragment))
    }

    private func decode(_ s: String) -> String { s.removingPercentEncoding ?? s }

    static func scheme(of href: String) -> String? {
        guard let colon = href.firstIndex(of: ":") else { return nil }
        let scheme = href[..<colon]
        guard let first = scheme.first, first.isLetter,
              scheme.allSatisfy({ $0.isLetter || $0.isNumber || "+-.".contains($0) }) else { return nil }
        return scheme.lowercased()
    }

    /// The nearest folder at or above `dir` that contains `.obsidian`.
    public static func findVaultRoot(from dir: URL, maxLevels: Int = 12) -> URL? {
        var current = dir.standardizedFileURL
        for _ in 0..<maxLevels {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: current.appendingPathComponent(".obsidian").path, isDirectory: &isDir),
               isDir.boolValue {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            current = parent
        }
        return nil
    }

    /// Files under `root`, skipping hidden folders and node_modules, at most `limit`.
    static func listFiles(under root: URL, limit: Int = 50_000) -> [URL] {
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                          options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return [] }
        var files: [URL] = []
        for case let url as URL in walker {
            if url.lastPathComponent == "node_modules" { walker.skipDescendants(); continue }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
            files.append(url)
            if files.count >= limit { break }
        }
        return files
    }
}
