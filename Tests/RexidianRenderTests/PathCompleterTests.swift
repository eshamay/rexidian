import Foundation
import Testing
@testable import RexidianRender

/// A folder tree in a fresh temporary folder, removed when the test ends.
final class TempTree {
    let root: URL

    init(_ files: [String], folders: [String] = []) throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("rexidian-tests-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        for folder in folders {
            try fm.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        for file in files {
            let url = root.appendingPathComponent(file)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("# \(file)\n".utf8).write(to: url)
        }
    }

    deinit { try? FileManager.default.removeItem(at: root) }
}

/// A file URL with no trailing slash, the form `PathQuery` returns.
func fileURL(_ path: String) -> URL { URL(fileURLWithPath: path, isDirectory: false) }

@Suite struct PathCompleterTests {
    let home = fileURL("/Users/someone")
    let base = fileURL("/work/notes")

    @Test func parseChoosesPathOrSearch() {
        func parse(_ t: String) -> PathQuery { PathQuery.parse(t, base: base, home: home) }
        #expect(parse("/tm") == .path(folder: fileURL("/"), typed: "/", prefix: "tm"))
        #expect(parse("/tmp/rex") == .path(folder: fileURL("/tmp"), typed: "/tmp/", prefix: "rex"))
        #expect(parse("~") == .path(folder: home, typed: "~/", prefix: ""))
        #expect(parse("~/no") == .path(folder: home, typed: "~/", prefix: "no"))
        #expect(parse("./a") == .path(folder: base, typed: "./", prefix: "a"))
        #expect(parse("sub/a") == .path(folder: fileURL("/work/notes/sub"), typed: "sub/", prefix: "a"))
        #expect(parse("../x") == .path(folder: fileURL("/work"), typed: "../", prefix: "x"))
        #expect(parse(".hid") == .path(folder: base, typed: "", prefix: ".hid"))
        #expect(parse("meet") == .search("meet"))
        #expect(parse("") == .search(""))
    }

    @Test func expandHandlesHomeRelativeAndAbsolute() {
        #expect(PathQuery.expand("~/a.md", base: base, home: home).path == "/Users/someone/a.md")
        #expect(PathQuery.expand("../b.md", base: base, home: home).path == "/work/b.md")
        #expect(PathQuery.expand("/tmp//c.md", base: base, home: home).path == "/tmp/c.md")
        #expect(PathQuery.expand("", base: base, home: home) == base)
    }

    @Test func pathModeListsFoldersFirstThenNotesByPrefixIgnoringCase() throws {
        let tree = try TempTree(["Alpha.md", "alps.md", "beta.md", "Album/x.md", "notes.txt", "pic.png"],
                                folders: ["alpine", "Other"])
        let c = PathCompleter(base: tree.root, home: home)
        let names = c.matches(for: "./al").map(\.name)
        #expect(names == ["Album/", "alpine/", "Alpha.md", "alps.md"])
        #expect(c.matches(for: "./").map(\.name) == ["Album/", "alpine/", "Other/", "Alpha.md", "alps.md", "beta.md"])
    }

    @Test func completionKeepsTheTypedFolder() throws {
        let tree = try TempTree(["sub/inner/n.md"])
        let c = PathCompleter(base: tree.root, home: home)
        #expect(c.matches(for: "./su").first?.completion == "./sub/")
        #expect(c.matches(for: tree.root.path + "/sub/").first?.completion == tree.root.path + "/sub/inner/")
        #expect(c.matches(for: "sub/inner/").first?.completion == "sub/inner/n.md")
    }

    @Test func hiddenEntriesOnlyAfterADot() throws {
        let tree = try TempTree(["a.md", ".secret.md"], folders: [".obsidian"])
        let c = PathCompleter(base: tree.root, home: home)
        #expect(c.matches(for: "./").map(\.name) == ["a.md"])
        #expect(c.matches(for: "./.").map(\.name) == [".obsidian/", ".secret.md"])
    }

    @Test func missingFolderHasNoMatches() {
        let c = PathCompleter(base: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)"), home: home)
        #expect(c.matches(for: "./").isEmpty)
        #expect(c.matches(for: "/nonexistent-folder-xyz/").isEmpty)
    }

    @Test func symlinkToAFolderIsAFolder() throws {
        let tree = try TempTree(["real/n.md"])
        try FileManager.default.createSymbolicLink(at: tree.root.appendingPathComponent("link"),
                                                   withDestinationURL: tree.root.appendingPathComponent("real"))
        let c = PathCompleter(base: tree.root, home: home)
        #expect(c.matches(for: "./l").first?.isFolder == true)
        #expect(c.matches(for: "./link/").map(\.name) == ["n.md"])
    }

    @Test func listNotesSkipsHiddenAndNodeModulesLikeFindMaxdepth4() throws {
        // `find DIR -maxdepth 4` reaches DIR/a/b/c/x.md but not DIR/a/b/c/d/x.md.
        let tree = try TempTree([
            "top.md", "a/one.md", "a/b/c/three.md", "a/b/c/d/four.md",
            ".git/x.md", ".obsidian/y.md", "node_modules/pkg/z.md", "a/skip.txt",
        ])
        #expect(PathCompleter.listNotes(under: tree.root) == ["a/b/c/three.md", "a/one.md", "top.md"])
    }

    @Test func searchNeedsTheIndexAndRanksWordStartsFirst() throws {
        let tree = try TempTree(["lessons.md", "Some Note.md", "deep/sub/snow.md"])
        let c = PathCompleter(base: tree.root, home: home)
        #expect(c.needsSearchIndex(for: "sn"))
        #expect(!c.needsSearchIndex(for: "./sn"))
        #expect(c.matches(for: "sn").isEmpty)
        c.setSearchIndex(PathCompleter.listNotes(under: tree.root))
        #expect(!c.needsSearchIndex(for: "sn"))
        let found = c.matches(for: "sn")
        // Two word starts beat a run inside one name; both beat a scattered match.
        #expect(found.map(\.name) == ["Some Note.md", "snow.md", "lessons.md"])
        #expect(found[1].detail == "deep/sub")
        #expect(found[1].completion == "deep/sub/snow.md")
        #expect(c.matches(for: "").count == 3)
        #expect(c.matches(for: "zzz").isEmpty)
    }

    @Test func resolveNoteAddsMdAndRefusesFolders() throws {
        let tree = try TempTree(["n.md", "plain"], folders: ["dir"])
        #expect(PathCompleter.resolveNote(tree.root.appendingPathComponent("n.md"))?.lastPathComponent == "n.md")
        #expect(PathCompleter.resolveNote(tree.root.appendingPathComponent("n"))?.lastPathComponent == "n.md")
        #expect(PathCompleter.resolveNote(tree.root.appendingPathComponent("plain"))?.lastPathComponent == "plain")
        #expect(PathCompleter.resolveNote(tree.root.appendingPathComponent("dir")) == nil)
        #expect(PathCompleter.resolveNote(tree.root.appendingPathComponent("missing")) == nil)
    }
}
