import Foundation

/// How the picker reads typed text.
///
/// Text that starts with `/`, `~/`, or `.`, or that contains `/`, is a path:
/// the folder before the last `/` is listed, narrowed to names that start
/// with the rest. Anything else searches the notes below the base folder.
public enum PathQuery: Equatable, Sendable {
    /// List `folder`. `typed` is the text up to and including the last `/`,
    /// kept as typed so completions read the way the user wrote them.
    case path(folder: URL, typed: String, prefix: String)
    case search(String)

    public static func parse(_ text: String, base: URL, home: URL) -> PathQuery {
        let text = text == "~" ? "~/" : text
        let isPath = text.hasPrefix("/") || text.hasPrefix("~/") || text.hasPrefix(".") || text.contains("/")
        guard isPath else { return .search(text) }
        guard let slash = text.lastIndex(of: "/") else {
            return .path(folder: expand("", base: base, home: home), typed: "", prefix: text)
        }
        let typed = String(text[...slash])
        let prefix = String(text[text.index(after: slash)...])
        return .path(folder: expand(typed, base: base, home: home), typed: typed, prefix: prefix)
    }

    /// An absolute, standardized URL for typed text: `~/` is the home
    /// folder, and a relative path starts at `base`.
    public static func expand(_ text: String, base: URL, home: URL) -> URL {
        let url: URL
        if text == "~" {
            url = home
        } else if text.hasPrefix("~/") {
            url = home.appendingPathComponent(String(text.dropFirst(2)))
        } else if text.hasPrefix("/") {
            url = URL(fileURLWithPath: text)
        } else if text.isEmpty {
            url = base
        } else {
            url = base.appendingPathComponent(text)
        }
        // Rebuilt from the path, so "/tmp/" and "/tmp" are the same URL (no trailing slash).
        return URL(fileURLWithPath: url.standardizedFileURL.path, isDirectory: false)
    }
}

/// One line in the picker.
public struct PathMatch: Equatable, Sendable {
    public let url: URL
    public let isFolder: Bool
    /// The name shown: a file name, or a folder name ending in `/`.
    public let name: String
    /// Shown faint on the right: the folder a search match is in, relative to the base.
    public let detail: String
    /// The text that Tab puts in the input for this match.
    public let completion: String
}

/// Lists folders and Markdown files for the picker as the user types.
///
/// Folder listings are cached for the life of the completer (one picker
/// session). The search index, the notes below the base folder, is built
/// separately with `listNotes(under:)`, off the main thread, and handed in
/// with `setSearchIndex(_:)`.
public final class PathCompleter {
    public let base: URL
    public let home: URL
    private var folders: [URL: [(name: String, isFolder: Bool)]] = [:]
    /// Paths of the notes below `base`, relative to it, or nil until loaded.
    public private(set) var searchIndex: [String]?

    public init(base: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.base = URL(fileURLWithPath: base.standardizedFileURL.path, isDirectory: false)
        self.home = URL(fileURLWithPath: home.standardizedFileURL.path, isDirectory: false)
    }

    public func setSearchIndex(_ paths: [String]) { searchIndex = paths }

    /// True when `text` searches and the index isn't loaded yet.
    public func needsSearchIndex(for text: String) -> Bool {
        if case .search = PathQuery.parse(text, base: base, home: home) { return searchIndex == nil }
        return false
    }

    public func expand(_ text: String) -> URL { PathQuery.expand(text, base: base, home: home) }

    public func matches(for text: String, limit: Int = 500) -> [PathMatch] {
        switch PathQuery.parse(text, base: base, home: home) {
        case let .path(folder, typed, prefix):
            return folderMatches(folder: folder, typed: typed, prefix: prefix, limit: limit)
        case let .search(query):
            return searchMatches(query, limit: limit)
        }
    }

    // MARK: path mode

    private func folderMatches(folder: URL, typed: String, prefix: String, limit: Int) -> [PathMatch] {
        let wanted = prefix.lowercased()
        let showHidden = prefix.hasPrefix(".")
        let entries = listing(of: folder).filter { entry in
            (showHidden || !entry.name.hasPrefix(".")) && entry.name.lowercased().hasPrefix(wanted)
        }
        let sorted = entries.sorted { a, b in
            if a.isFolder != b.isFolder { return a.isFolder }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return sorted.prefix(limit).map { entry in
            PathMatch(url: folder.appendingPathComponent(entry.name, isDirectory: entry.isFolder),
                      isFolder: entry.isFolder,
                      name: entry.isFolder ? entry.name + "/" : entry.name,
                      detail: "",
                      completion: typed + entry.name + (entry.isFolder ? "/" : ""))
        }
    }

    /// The folders and Markdown files in `folder` (cached). Symlinks to folders count as folders.
    private func listing(of folder: URL) -> [(name: String, isFolder: Bool)] {
        if let cached = folders[folder] { return cached }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        var result: [(name: String, isFolder: Bool)] = []
        for name in names {
            var isDir: ObjCBool = false
            let path = folder.appendingPathComponent(name).path
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                result.append((name, true))
            } else if Self.isNote(name) {
                result.append((name, false))
            }
        }
        folders[folder] = result
        return result
    }

    static func isNote(_ name: String) -> Bool { name.lowercased().hasSuffix(".md") }

    // MARK: search mode

    private func searchMatches(_ query: String, limit: Int) -> [PathMatch] {
        guard let index = searchIndex else { return [] }
        let ranked: [String]
        if query.isEmpty {
            ranked = Array(index.prefix(limit))
        } else {
            let q = Array(query.lowercased())
            var scored: [(path: String, score: Int)] = []
            for path in index {
                if let score = Self.fuzzyScore(q, path) { scored.append((path, score)) }
            }
            scored.sort { a, b in
                if a.score != b.score { return a.score > b.score }
                return a.path.localizedStandardCompare(b.path) == .orderedAscending
            }
            ranked = scored.prefix(limit).map { $0.path }
        }
        return ranked.map { rel in
            let url = base.appendingPathComponent(rel)
            let parent = (rel as NSString).deletingLastPathComponent
            return PathMatch(url: url, isFolder: false, name: url.lastPathComponent,
                             detail: parent, completion: rel)
        }
    }

    /// Scores `path` for a query whose characters must appear in it in order,
    /// ignoring case. Matches at the start of a name or word and runs of
    /// consecutive characters score higher; longer paths score a little lower.
    /// Nil when the query doesn't match.
    static func fuzzyScore(_ query: [Character], _ path: String) -> Int? {
        guard let first = query.first else { return 0 }
        let chars = Array(path.lowercased())
        let nameStart = (chars.lastIndex(of: "/") ?? -1) + 1
        // Matches greedily from each place the first character appears, and keeps the best.
        var best: Int?
        for start in chars.indices where chars[start] == first {
            var qi = 0, score = 0, last = -2
            for i in start..<chars.count where qi < query.count && chars[i] == query[qi] {
                var s = 1
                if i == 0 || "/-_ .".contains(chars[i - 1]) { s += 8 }
                if last == i - 1 { s += 5 }
                if i >= nameStart { s += 2 }
                score += s
                last = i
                qi += 1
            }
            if qi == query.count { best = max(best ?? Int.min, score) }
        }
        return best.map { $0 * 16 - chars.count }
    }

    /// The Markdown files below `root`, as paths relative to it, sorted.
    /// Like the 0.2.0 picker's `find -maxdepth 4`: at most four folders down,
    /// skipping hidden files and folders (`.git`, `.obsidian`) and `node_modules`.
    public static func listNotes(under root: URL, maxDepth: Int = 4, limit: Int = 20_000) -> [String] {
        // The path-based walker yields paths relative to the root as given,
        // so /tmp stays /tmp (the URL walker can report /private/tmp).
        guard let walker = FileManager.default.enumerator(atPath: root.standardizedFileURL.path) else { return [] }
        var out: [String] = []
        while let rel = walker.nextObject() as? String {
            let name = (rel as NSString).lastPathComponent
            let isDir = walker.fileAttributes?[.type] as? FileAttributeType == .typeDirectory
            if name.hasPrefix(".") || (isDir && (name == "node_modules" || walker.level >= maxDepth)) {
                if isDir { walker.skipDescendants() }
                continue
            }
            guard !isDir, isNote(name) else { continue }
            out.append(rel)
            if out.count >= limit { break }
        }
        return out.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// A note at `url`: the file itself if it's a readable file, or, as in
    /// Obsidian, the same path with `.md` added when the path has no extension.
    public static func resolveNote(_ url: URL) -> URL? {
        func isReadableFile(_ u: URL) -> Bool {
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) && !isDir.boolValue
                && FileManager.default.isReadableFile(atPath: u.path)
        }
        if isReadableFile(url) { return url }
        if url.pathExtension.isEmpty {
            let note = url.appendingPathExtension("md")
            if isReadableFile(note) { return note }
        }
        return nil
    }
}
