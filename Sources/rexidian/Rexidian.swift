import AppKit
import ArgumentParser
import Foundation
import RexidianKitty
import RexidianRender
import RexidianTerminal

@main
struct Rexidian: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "rexidian",
        abstract: "View Markdown in a Rex pane the way Obsidian's Reading view shows it.",
        discussion: """
        With a folder, or nothing, it starts with a picker: type a path or part of a note's name, \
        Tab completes, Enter opens. Ctrl-O opens the picker from a note. \
        Keys: j/k or arrows scroll a line, space/b a page, d/u half a page, g/G top/bottom, \
        o shows the outline, / searches (n/N next/previous), y copies the selection, \
        Esc clears the selection and search, Left/Backspace/[ and Right/] go back and forward, \
        r reloads, t switches light/dark, +/-/0 zoom, q quits. \
        Click links, callout titles, and the arrows in the top row; drag, or double/triple click, to select. \
        The view reloads by itself when the file changes. Full list: docs/usage.md.
        """,
        version: "0.2.0"
    )

    enum Theme: String, ExpressibleByArgument, CaseIterable, Sendable {
        case auto, light, dark
    }

    @Argument(help: "The Markdown file to show, or a folder to pick one from (default: the current folder).",
              completion: .file())
    var file: String?

    @Option(help: "Color theme. auto follows the terminal background (OSC 11).")
    var theme: Theme = .auto

    @Flag(help: "Show the file name as an H1 above the note, like Obsidian's inline title.")
    var title = false

    @Option(help: "Text size multiplier.")
    var zoom: Double = 1.0

    @Flag(help: "Send images as PNG files instead of shared memory.")
    var noSharedMemory = false

    @Option(help: "Append diagnostics to this file.")
    var log: String?

    @Option(help: "Render to a PNG file at this path instead of showing the note, then exit.")
    var exportPng: String?

    @Option(help: "With --export-png: page width in CSS pixels.")
    var exportWidth: Int = 800

    @Option(help: "With --export-png: pixels per CSS pixel.")
    var exportScale: Double = 2

    func validate() throws {
        guard zoom > 0.2 && zoom < 5 else { throw ValidationError("--zoom must be between 0.2 and 5") }
    }

    func run() throws {
        let given = URL(fileURLWithPath: file ?? FileManager.default.currentDirectoryPath).standardizedFileURL
        var isDir: ObjCBool = false
        let isFolder = FileManager.default.fileExists(atPath: given.path, isDirectory: &isDir) && isDir.boolValue
        // As in Obsidian, a note can be named without its extension.
        let note = isFolder ? nil : PathCompleter.resolveNote(given)
        guard isFolder || note != nil else {
            throw ValidationError("Can't read \(file ?? given.path)")
        }
        if exportPng != nil && note == nil {
            throw ValidationError("--export-png needs a Markdown file, not a folder")
        }
        guard let index = WebCore.indexURL() else {
            throw ValidationError("Can't find the web core (index.html). Build it with `make web`, or set REXIDIAN_WEB_DIR.")
        }
        if exportPng == nil && !RawTerminal.isInteractive {
            throw ValidationError("rexidian needs a terminal. Run it in a Rex pane, or use --export-png.")
        }

        MainActor.assumeIsolated {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            if let exportPng, let note {
                let exporter = Exporter(file: note, indexURL: index, output: URL(fileURLWithPath: exportPng),
                                        cssWidth: Double(exportWidth), scale: exportScale,
                                        theme: theme == .dark ? "dark" : "light",
                                        inlineTitle: title)
                Self.keepAlive = exporter
                exporter.start()
            } else {
                let viewer = Viewer(options: .init(file: note, pickFolder: isFolder ? given : nil,
                                                   theme: theme, inlineTitle: title, zoom: zoom,
                                                   transport: noSharedMemory ? .pngFile : .sharedMemory,
                                                   logURL: log.map { URL(fileURLWithPath: $0) }),
                                    indexURL: index)
                Self.keepAlive = viewer
                viewer.start()
            }
            app.run()
        }
    }

    @MainActor static var keepAlive: AnyObject?
}
