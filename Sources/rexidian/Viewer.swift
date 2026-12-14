import AppKit
import Foundation
import RexidianKitty
import RexidianRender
import RexidianTerminal

/// The read-only viewer: renders a note in the web core, cuts the page into
/// tiles, sends them with kitty graphics, and scrolls by re-placing crops.
///
/// Rules from measuring Rex (S1–S8 in docs/architecture.md § Measured Rex behavior):
/// - Never clear the screen with ED 2 while images are stored; Rex deletes
///   their data (S3). Text is erased line by line.
/// - Place with q=1 and re-send a tile when the terminal answers ENOENT (S3).
/// - Rex batches key repeat; apply every key in a read, then draw once (S3).
/// - The pane size follows whichever client typed last; re-render at the new
///   pixel width on every resize (S3/S4).
/// - Layout changes after render when images, fonts, math, and diagrams load (S2).
@MainActor
final class Viewer {
    struct Options {
        /// The note to show, or nil to start with the picker on `pickFolder`.
        var file: URL?
        var pickFolder: URL?
        var theme: Rexidian.Theme
        var inlineTitle: Bool
        var zoom: Double
        var transport: ImageTransport.Method
        var logURL: URL?
    }

    private let options: Options
    private let host: RenderHost
    private let transport: ImageTransport
    private let terminal = RawTerminal()
    private var decoder = InputDecoder()
    private var sources: [any DispatchSourceProtocol] = []
    private var watcher: FileWatcher?

    // Terminal and probe state
    private var size = TerminalSize(columns: 80, rows: 24, pixelWidth: 0, pixelHeight: 0)
    private var kittyOK: Bool?
    private var backgroundReply: String?
    private var messageRows = 0

    // Document state
    /// The note shown, or nil before the first one is picked.
    private var currentFile: URL?
    /// Notes visited before (Backspace) and after (]) the current one, with their scroll rows.
    private var backStack: [(URL, Int)] = []
    private var forwardStack: [(URL, Int)] = []
    /// A heading to scroll to once the next render finishes.
    private var pendingFragment: String?
    private var markdown = ""
    private var theme = "light"
    private var zoom: Double
    private var scale = 1.0
    private var layout: TileLayout?
    private var scrollRow = 0
    private var generation = 0

    // Tiles of the current layout: index -> pixel height of the image the terminal holds.
    private var sentTiles: [Int: Int] = [:]
    private var placedTiles: Set<Int> = []
    /// Image ids of the current layout are `idBase + tile index`. Every layout
    /// gets a fresh range, so a late reply or a delete for an old layout can
    /// never hit a current tile.
    private var idBase: UInt32 = 1
    /// Images from older layouts, still on screen until the next frame replaces them.
    private var staleIDs: Set<UInt32> = []
    /// Decoded bytes of every image this viewer has on the terminal (current and stale).
    private var storedBytes: [UInt32: Int] = [:]
    private var lastRecovery: [Int: Date] = [:]
    /// Rex keeps about 128 MiB of kitty images per terminal and evicts the
    /// oldest first, even if it's on screen (spike S6). Stay well under that.
    private let imageBudget = 100 * 1024 * 1024

    // Work queue flags, processed in order by `work()`.
    private var needsReload = false
    private var needsRender = false
    private var needsRetile = false
    private var needsDraw = false
    private var working = false
    /// False until the page has loaded and the terminal probe has answered.
    /// A new split is resized right after it opens; before this flag, that
    /// resize ran a render on a page still loading, which failed and flashed
    /// "Render failed" until the real first render replaced it.
    private var ready = false
    private var retileTimer: DispatchWorkItem?
    /// Clicks in pane pixels (0-based), applied in order.
    private var pendingClicks: [(x: Int, y: Int, count: Int)] = []

    // Selection
    private var gesture = PointerGesture()
    private struct SelectionRequest {
        var anchorX: Int, anchorDocY: Int, focusX: Int, focusY: Int, final: Bool
    }
    /// The newest drag position. Drags arrive faster than tiles can be taken
    /// again, so only the latest one is applied.
    private var pendingSelection: SelectionRequest?
    /// Text the page has selected now ("" when nothing is selected).
    private var selectionText = ""
    /// True when the selection began with a double or triple tap. Rex for
    /// iPad never reports finger drags (spike S7), so a tap then extends the
    /// selection instead of clearing it. A selection made by dragging still
    /// clears on the next click.
    private var tapSelection = false
    private var needsClearSelection = false
    private var statusTimer: DispatchWorkItem?

    // Outline: the note's headings drawn as text rows in place of the tiles.
    private var outline: OutlineList?
    private var outlineHeadings: [RenderHost.Heading] = []
    private var needsOpenOutline = false

    // Search: `/` opens the bar on the bottom row; n and N move between matches.
    private var searchBar: SearchBar?
    /// The query whose matches are highlighted ("" when none).
    private var searchQuery = ""
    private var searchResult = RenderHost.SearchResult.none
    private var needsSearch = false
    private var needsClearSearch = false
    private var pendingSearchStep = 0
    /// The bar was drawn on the bottom row, which must be erased once it closes.
    private var searchBarDrawn = false

    // Picker: Ctrl-O, or the first screen when started without a note.
    private var picker: PathPicker?

    // Help: `?` or the header's `?` shows every key, over the note or the outline.
    private var help: HelpScreen?
    private var completer: PathCompleter?
    /// The matches the picker shows, in its order.
    private var pickerMatches: [PathMatch] = []
    /// The completer whose search index is being built, if any.
    private var indexingFor: PathCompleter?

    // Header: back and forward arrows and the note name on the top row.
    // The tiles start below it. A pane too short to spare a row gets none.
    private var headerRows: Int { size.rows >= 3 ? NavHeader.rows : 0 }
    /// Height of the header in pane pixels: where the note's first row starts.
    private var headerPixels: Int {
        guard headerRows > 0, size.rows > 0 else { return 0 }
        return Int((Double(headerRows) * Double(size.pixelHeight) / Double(size.rows)).rounded())
    }
    private var header: NavHeader {
        NavHeader(canGoBack: !backStack.isEmpty, canGoForward: !forwardStack.isEmpty,
                  title: currentFile?.lastPathComponent ?? "")
    }

    init(options: Options, indexURL: URL) {
        self.options = options
        currentFile = options.file
        zoom = options.zoom
        host = RenderHost(indexURL: indexURL)
        transport = ImageTransport(method: options.transport)
        host.onLayout = { [weak self] layout in self?.layoutChanged(layout) }
    }

    // MARK: lifecycle

    func start() {
        terminal.enter()
        let name = currentFile?.lastPathComponent ?? "Rexidian"
        writeOut(Control.alternateScreenOn + Control.cursorHide + Control.mouseOn
                 + TerminalReport.title(name) + TerminalReport.status(.working, message: name))
        var probe = Kitty.query(id: 31).encoded
        if options.theme == .auto { probe += TerminalReport.backgroundQuery }
        writeOut(probe)
        size = TerminalSize.current() ?? size
        showMessage(currentFile.map { "Opening \($0.lastPathComponent)…" } ?? "Starting…")
        installSources()
        watchCurrentFile()

        Task {
            do {
                try await host.load()
            } catch {
                fail("\(error)")
                return
            }
            await waitForProbe()
            if kittyOK == false {
                fail("This terminal doesn't support kitty graphics, which Rexidian needs. Run it in Rex.")
                return
            }
            theme = resolveTheme()
            ready = true
            if currentFile == nil {
                writeOut(TerminalReport.status(.clear))
                openPicker(base: options.pickFolder ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
            } else {
                needsReload = true
            }
            kick()
        }
    }

    private func watchCurrentFile() {
        watcher?.stop()
        guard let currentFile else { return }
        watcher = FileWatcher(url: currentFile) { [weak self] in
            self?.log("file changed")
            self?.needsReload = true
            self?.kick()
        }
    }

    // MARK: navigation

    /// Opens another note in place. The current note and scroll position go on the back stack.
    private func open(_ url: URL, fragment: String?, recordHistory: Bool = true, scrollTo row: Int = 0) {
        if recordHistory, let currentFile {
            backStack.append((currentFile, scrollRow))
            forwardStack.removeAll()
        }
        log("open \(url.path)\(fragment.map { "#" + $0 } ?? "")")
        currentFile = url
        pendingFragment = fragment
        scrollRow = row
        writeOut(TerminalReport.title(url.lastPathComponent))
        watchCurrentFile()
        needsReload = true
    }

    private func goBack() {
        guard let currentFile, let (url, row) = backStack.popLast() else { return }
        forwardStack.append((currentFile, scrollRow))
        open(url, fragment: nil, recordHistory: false, scrollTo: row)
    }

    private func goForward() {
        guard let currentFile, let (url, row) = forwardStack.popLast() else { return }
        backStack.append((currentFile, scrollRow))
        open(url, fragment: nil, recordHistory: false, scrollTo: row)
    }

    private func follow(href: String, isInternal: Bool) async {
        guard let currentFile else { return }
        let target = LinkResolver(currentFile: currentFile).resolve(href: href, internal: isInternal)
        log("link \(href) -> \(target)")
        switch target {
        case let .external(url):
            openOnDevice(url.absoluteString)
        case let .file(url):
            // Opening a file runs its default app; for scripts, apps, and
            // installers that means running them. Only open documents and media.
            if Self.safeFileExtensions.contains(url.pathExtension.lowercased()) {
                openOnDevice(url.path)
            } else {
                log("refused to open \(url.path)")
                writeOut(TerminalReport.status(.error, message: "Won't open \(url.lastPathComponent) from a link"))
            }
        case let .note(url, fragment):
            if url.standardizedFileURL == currentFile.standardizedFileURL {
                if let fragment { await scrollToHeading(fragment) }
            } else {
                open(url, fragment: fragment)
            }
        case let .fragment(fragment):
            await scrollToHeading(fragment)
        case let .unresolved(name):
            writeOut(TerminalReport.status(.error, message: "No note named \(name)"))
        case .ignored:
            break
        }
    }

    private func scrollToHeading(_ fragment: String) async {
        guard let layout, let y = await host.anchor(fragment) else {
            log("no heading \(fragment)")
            return
        }
        scrollRow = layout.clampScroll(Int(y * scale / layout.cellHeight))
        needsDraw = true
    }

    /// `rex open` opens a URL or file on the computer or iPad showing this
    /// pane, which may not be the machine Rexidian runs on. It needs Remote
    /// Control turned on in the Rex app (Settings > General). When Rex
    /// refuses, the link opens on this Mac with `open` instead, and the tab
    /// status says why.
    private func openOnDevice(_ target: String) {
        guard let rex = Self.findRex() else {
            log("rex not found; opening \(target) on this Mac")
            openLocally(target)
            return
        }
        let process = Process()
        process.executableURL = rex
        process.arguments = ["open", "--", target]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let stderr = Pipe()
        process.standardError = stderr
        process.terminationHandler = { [weak self] finished in
            let message = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let status = finished.terminationStatus
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard status != 0 else { return }
                    self.log("rex open failed (\(status)): \(message)")
                    self.openLocally(target)
                    let hint = message.contains("Remote Control")
                        ? "Opened on this Mac. To open links on the device you're using, turn on Remote Control in Rex Settings > General."
                        : "rex open failed; opened on this Mac"
                    writeOut(TerminalReport.status(.error, message: hint))
                }
            }
        }
        do {
            try process.run()
        } catch {
            log("rex open couldn't start: \(error)")
            openLocally(target)
        }
    }

    /// Opens a URL or file with macOS `open` on the machine Rexidian runs on.
    private func openLocally(_ target: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = [target]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { log("open failed: \(error)") }
    }

    static let safeFileExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "tif", "tiff", "heic", "avif",
        "pdf", "txt", "csv", "json", "mp3", "m4a", "wav", "flac", "ogg", "mp4", "m4v", "mov", "webm",
    ]

    private static func findRex() -> URL? {
        let env = ProcessInfo.processInfo.environment
        var dirs: [String] = []
        if let bin = env["REX_BIN_DIR"] { dirs.append(bin) }
        dirs += (env["PATH"] ?? "").split(separator: ":").map(String.init)
        dirs.append(NSHomeDirectory() + "/.local/bin")
        for dir in dirs {
            let path = (dir as NSString).appendingPathComponent("rex")
            if FileManager.default.isExecutableFile(atPath: path) { return URL(fileURLWithPath: path) }
        }
        return nil
    }

    private func waitForProbe() async {
        let deadline = Date().addingTimeInterval(0.4)
        while Date() < deadline {
            let themeKnown = options.theme != .auto || backgroundReply != nil
            if kittyOK != nil && themeKnown { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func resolveTheme() -> String {
        switch options.theme {
        case .light: return "light"
        case .dark: return "dark"
        case .auto:
            if let reply = backgroundReply, let dark = BackgroundColor.isDark(osc11Reply: "rgb:" + reply.replacingOccurrences(of: "rgb:", with: "")) {
                return dark ? "dark" : "light"
            }
            return "light"
        }
    }

    func quit(status: Int32 = 0) -> Never {
        watcher?.stop()
        writeOut(SyncOutput.end + Kitty.deleteAll().encoded + Control.mouseOff + Control.cursorShow
                 + Control.alternateScreenOff + TerminalReport.status(.clear))
        terminal.restore()
        exit(status)
    }

    private func fail(_ message: String) {
        log("error: \(message)")
        writeOut(TerminalReport.status(.error, message: message))
        showMessage(message + "  (q quits)")
    }

    private func installSources() {
        let stdinSource = DispatchSource.makeReadSource(fileDescriptor: STDIN_FILENO, queue: .main)
        stdinSource.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                var buf = [UInt8](repeating: 0, count: 8192)
                let n = read(STDIN_FILENO, &buf, buf.count)
                guard let self else { return }
                if n <= 0 { self.quit() }
                self.handle(self.decoder.feed(Array(buf[0..<n])))
                if self.decoder.hasPendingEscape {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                        MainActor.assumeIsolated {
                            guard let self, self.decoder.hasPendingEscape else { return }
                            self.handle(self.decoder.flush())
                        }
                    }
                }
            }
        }
        stdinSource.resume()
        sources.append(stdinSource)

        signal(SIGWINCH, SIG_IGN)
        let winch = DispatchSource.makeSignalSource(signal: SIGWINCH, queue: .main)
        winch.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.sizeMayHaveChanged() }
        }
        winch.resume()
        sources.append(winch)

        for sig in [SIGTERM, SIGHUP, SIGINT] {
            signal(sig, SIG_IGN)
            let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            s.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { exit(0) }
                    self.quit()
                }
            }
            s.resume()
            sources.append(s)
        }
    }

    // MARK: input

    private func handle(_ events: [InputEvent]) {
        var delta = 0
        var jump: Int?
        let page = max(1, (layout?.rows ?? size.rows) - 1)
        for event in events {
            if picker != nil, handlePicker(event) { continue }
            if help != nil, handleHelp(event) { continue }
            if outline != nil, handleOutline(event) { continue }
            if searchBar != nil, handleSearchBar(event) { continue }
            switch event {
            case let .key(key):
                // When a key changes here, update KeyHelp (and docs/usage.md) to match.
                switch key {
                case .character("q"), .control("c"), .control("q"): quit()
                case .character("?"): openHelp()
                case .character("o"): needsOpenOutline = true
                case .control("o"):
                    openPicker(base: currentFile?.deletingLastPathComponent()
                        ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
                case .character("j"), .down, .control("e"), .control("n"), .enter: delta += 1
                case .character("k"), .up, .control("y"), .control("p"): delta -= 1
                case .character(" "), .pageDown, .control("f"): delta += page
                case .character("b"), .pageUp, .control("b"): delta -= page
                case .character("d"), .control("d"): delta += size.rows / 2
                case .character("u"), .control("u"): delta -= size.rows / 2
                case .character("g"), .home: jump = 0; delta = 0
                case .character("G"), .end: jump = Int.max; delta = 0
                case .character("r"):
                    needsReload = true
                case .backspace, .character("["), .left:
                    goBack()
                case .character("]"), .right:
                    goForward()
                case .character("t"):
                    theme = theme == "light" ? "dark" : "light"
                    needsRender = true
                case .character("+"), .character("="):
                    zoom = min(3, zoom * 1.1); needsRender = true
                case .character("-"):
                    zoom = max(0.5, zoom / 1.1); needsRender = true
                case .character("0"):
                    zoom = options.zoom; needsRender = true
                case .character("y"):
                    copy(selectionText)
                    // Ends a tap selection, which would otherwise keep growing with every tap.
                    if tapSelection { needsClearSelection = true }
                case .escape:
                    if !selectionText.isEmpty { needsClearSelection = true }
                    if !searchQuery.isEmpty { needsClearSearch = true }
                case .character("/"):
                    searchBar = SearchBar()
                    needsDraw = true
                case .character("n"):
                    if !searchQuery.isEmpty { pendingSearchStep += 1 }
                case .character("N"):
                    if !searchQuery.isEmpty { pendingSearchStep -= 1 }
                default: break
                }
            case let .wheel(lines, _, _):
                // One row per event: Rex already sends about one wheel event per
                // row of trackpad travel, so multiplying made momentum scrolls fly.
                delta += lines
            case let .kittyReply(body):
                handleReply(body)
            case let .backgroundColor(value):
                backgroundReply = value
            case .mouse, .drag:
                // With mode 1016 positions are in pixels. A press and release in
                // place is a click; moving with the button held selects text.
                // Pane y minus the header is note y, so the gesture's anchor is in document pixels.
                let scrollPixels = layout.map { $0.pixelY(row: $0.clampScroll(scrollRow + delta)) } ?? 0
                switch gesture.handle(event, scrollPixels: scrollPixels - headerPixels) {
                case let .click(x, y, count)?:
                    pendingClicks.append((x, y, count))
                case let .select(anchorX, anchorDocY, focusX, focusY, final)?:
                    // A release that hasn't been applied yet still has to copy; the next drag can wait.
                    if pendingSelection?.final == true && !final { break }
                    pendingSelection = SelectionRequest(anchorX: anchorX, anchorDocY: anchorDocY,
                                                        focusX: focusX, focusY: focusY, final: final)
                    // Dragging into the top row of the note (or the header above it) or the
                    // bottom row scrolls, so a selection can run past the pane.
                    if !final, let layout {
                        let edge = Int(layout.cellHeight)
                        if focusY < headerPixels + edge { delta -= 1 } else if focusY >= size.pixelHeight - edge { delta += 1 }
                    }
                case nil:
                    break
                }
            case .paste:
                break
            }
        }
        if let layout, jump != nil || delta != 0 {
            let target = jump.map { $0 == Int.max ? layout.endScrollRow : 0 } ?? scrollRow
            let row = layout.clampScroll(target + delta)
            if row != scrollRow {
                scrollRow = row
                needsDraw = true
            }
        }
        kick()
    }

    private func handleReply(_ body: String) {
        guard let reply = KittyReply(body: body) else { return }
        if reply.imageID == 31 {
            kittyOK = reply.isOK
            return
        }
        guard !reply.isOK else { return }
        log("kitty reply: \(body)")
        guard reply.errorCode == "ENOENT", let id = reply.imageID else { return }
        storedBytes[id] = nil
        staleIDs.remove(id)
        // Only ids in the current layout's range map to tiles; ignore replies about old layouts.
        guard let layout, id >= idBase, id < idBase + UInt32(layout.tileCount) else { return }
        let index = Int(id - idBase)
        let now = Date()
        if let last = lastRecovery[index], now.timeIntervalSince(last) < 1 { return }
        lastRecovery[index] = now
        sentTiles[index] = nil
        placedTiles.remove(index)
        needsDraw = true
        kick()
    }

    private func sizeMayHaveChanged() {
        guard let current = TerminalSize.current(), current != size else { return }
        log("resize \(size.columns)x\(size.rows)@\(size.pixelWidth)x\(size.pixelHeight) -> \(current.columns)x\(current.rows)@\(current.pixelWidth)x\(current.pixelHeight)")
        needsRender = true
        kick()
    }

    private func layoutChanged(_ change: RenderHost.Layout) {
        let gen: Int
        switch change {
        case let .resized(_, g), let .settled(_, g): gen = g
        }
        guard gen == generation else { return }
        // Images often load one after another; wait for the burst to end.
        retileTimer?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.needsRetile = true
                self?.kick()
            }
        }
        retileTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
    }

    // MARK: work loop

    /// Runs queued work one step at a time. Snapshots scroll the page, so
    /// nothing else may touch the web view while one is in progress.
    private func kick() {
        guard !working else { return }
        working = true
        Task {
            await work()
            working = false
        }
    }

    private func work() async {
        // Work queued during startup (a resize, a file change, a key) waits
        // here and runs once start() sets `ready`.
        guard ready else { return }
        while true {
            if needsReload {
                needsReload = false
                readFile()
                needsRender = true
                continue
            }
            if needsRender {
                needsRender = false
                needsRetile = false
                await render()
                continue
            }
            if needsClearSearch {
                needsClearSearch = false
                await clearSearch()
                continue
            }
            if needsSearch {
                needsSearch = false
                await runSearch()
                continue
            }
            if pendingSearchStep != 0 {
                let delta = pendingSearchStep
                pendingSearchStep = 0
                await stepSearch(delta)
                continue
            }
            if needsOpenOutline {
                needsOpenOutline = false
                await openOutline()
                continue
            }
            if !pendingClicks.isEmpty {
                let click = pendingClicks.removeFirst()
                await handleClick(x: click.x, y: click.y, count: click.count)
                continue
            }
            if let request = pendingSelection {
                pendingSelection = nil
                await applySelection(request)
                continue
            }
            if needsClearSelection {
                needsClearSelection = false
                await clearSelection()
                continue
            }
            if needsRetile {
                needsRetile = false
                await retile()
                continue
            }
            if needsDraw {
                needsDraw = false
                await draw()
                continue
            }
            if let index = nextPrefetch() {
                await sendTile(index)
                continue
            }
            return
        }
    }

    private func readFile() {
        guard let currentFile else { return }
        do {
            markdown = try String(contentsOf: currentFile, encoding: .utf8)
        } catch {
            log("read failed: \(error)")
            // Keep showing the last version; the watcher retries on the next change.
        }
    }

    private func render() async {
        guard let current = TerminalSize.current(), current.pixelWidth > 0, current.pixelHeight > 0,
              current.rows > 0, current.columns > 0
        else {
            showMessage("Waiting for the pane's pixel size…")
            return
        }
        // Nothing to render before the first note is picked; just follow the pane's size.
        guard let currentFile else {
            size = current
            if picker != nil { drawPicker() }
            return
        }
        let resized = current != size
        let anchor = layout.map { Double(scrollRow) / Double(max(1, $0.documentRows)) }
        size = current
        let cellHeight = Double(size.pixelHeight) / Double(size.rows)
        // Obsidian's 16 px body text set against the terminal's row height.
        scale = max(0.5, cellHeight / 16.0) * zoom
        let cssWidth = Double(size.pixelWidth) / scale
        let tileRows = TileLayout.tileRows(cellHeight: cellHeight, pixelWidth: size.pixelWidth)
        let rowCss = cellHeight / scale
        host.setViewport(width: cssWidth, height: Double(tileRows + 2) * rowCss)
        writeOut(TerminalReport.status(.working, message: currentFile.lastPathComponent))
        do {
            let result = try await host.render(markdown: markdown, theme: theme,
                                               baseURL: currentFile.deletingLastPathComponent(),
                                               inlineTitle: options.inlineTitle
                                                   ? currentFile.deletingPathExtension().lastPathComponent : nil)
            generation = result.generation
            selectionText = ""  // the page was replaced, and the selection with it
            tapSelection = false
            await applyLayout(contentCssHeight: result.height)
            if resized, let anchor, let layout {
                scrollRow = layout.clampScroll(Int((anchor * Double(layout.documentRows)).rounded()))
            }
            if let fragment = pendingFragment {
                pendingFragment = nil
                await scrollToHeading(fragment)
            }
            // Heading positions move with the width, zoom, and file contents.
            // The new page has no highlights; find the matches again.
            if !searchQuery.isEmpty || searchBar != nil { needsSearch = true }
            if outline != nil, let headings = try? await host.headings() {
                outlineHeadings = headings
                outline?.update(items: headings.map { .init(level: $0.level, text: $0.text) })
            }
            log("render gen \(generation): \(Int(cssWidth))x\(Int(result.height)) css, scale \(String(format: "%.2f", scale)), \(layout?.documentRows ?? 0) rows")
            await draw()
            writeOut(TerminalReport.status(.clear))
        } catch {
            fail("Render failed: \(error)")
        }
    }

    /// Passes a click to the page. Folding a callout changes the page, so the
    /// tiles are taken again right away rather than waiting for a layout
    /// message (ResizeObserver may not run in a web view with no window).
    private func handleClick(x: Int, y: Int, count: Int) async {
        guard let layout else { return }
        // The header's arrows. Every click counts, so a quick double click goes back twice.
        if y < headerPixels {
            let cellWidth = Double(size.pixelWidth) / Double(max(1, size.columns))
            switch NavHeader.hit(column: Int(Double(x) / cellWidth) + 1, columns: size.columns) {
            case .back?: goBack()
            case .forward?: goForward()
            case .help?: openHelp()
            case nil: break
            }
            return
        }
        let cssX = Double(x) / scale
        let cssY = Double(layout.pixelY(row: scrollRow) + y - headerPixels) / scale
        // Double tap selects a word, triple tap a paragraph; then taps extend it.
        if count >= 2 {
            await tapSelect(count >= 3 ? .block : .word, cssX: cssX, cssY: cssY)
            return
        }
        if tapSelection && !selectionText.isEmpty {
            await tapSelect(.extend, cssX: cssX, cssY: cssY)
            return
        }
        // A click anywhere drops the selection, as in Obsidian.
        if !selectionText.isEmpty { await clearSelection() }
        do {
            let result = try await host.click(x: cssX, y: cssY)
            log("click \(x),\(y) px -> css \(Int(cssX)),\(Int(cssY)): \(result.target) \(result.href ?? "")")
            if result.target == "fold" { needsRetile = true }
            if result.target == "link", let href = result.href {
                await follow(href: href, isInternal: result.isInternal)
            }
        } catch {
            log("click failed: \(error)")
        }
    }

    /// Selects the text under a drag and shows it. On release the text goes to
    /// the clipboard of whichever device is showing the pane (OSC 52; Rex
    /// forwards it to the client).
    private func applySelection(_ request: SelectionRequest) async {
        guard let layout else { return }
        let started = Date()
        // A drag into the header at the top of the note lands above the page; clamp it to the first line.
        let focusDocY = max(0, layout.pixelY(row: scrollRow) + request.focusY - headerPixels)
        do {
            selectionText = try await host.select(fromX: Double(request.anchorX) / scale,
                                                  y: Double(max(0, request.anchorDocY)) / scale,
                                                  toX: Double(request.focusX) / scale,
                                                  y: Double(focusDocY) / scale)
        } catch {
            log("select failed: \(error)")
            return
        }
        tapSelection = false
        if request.final {
            log("selected \(selectionText.count) characters")
            copy(selectionText)
        }
        // A newer drag is already waiting; it re-takes the tiles itself.
        if pendingSelection != nil { return }
        await retile()
        log("selection frame \(Int(Date().timeIntervalSince(started) * 1000)) ms\(request.final ? " (final)" : "")")
    }

    /// Selects a word or paragraph, or extends the selection, and copies the result.
    private func tapSelect(_ unit: RenderHost.SelectionUnit, cssX: Double, cssY: Double) async {
        do {
            selectionText = try await host.select(unit, x: cssX, y: cssY)
        } catch {
            log("\(unit.rawValue) failed: \(error)")
            return
        }
        tapSelection = !selectionText.isEmpty
        log("\(unit.rawValue) at css \(Int(cssX)),\(Int(cssY)): \(selectionText.count) characters")
        copy(selectionText)
        await retile()
    }

    private func clearSelection() async {
        await host.clearSelection()
        selectionText = ""
        tapSelection = false
        needsRetile = true
    }

    /// Puts `text` on the clipboard of the device showing the pane.
    private func copy(_ text: String) {
        guard !text.isEmpty else { return }
        writeOut(TerminalReport.clipboard(text))
        flashStatus("Copied \(text.count) characters")
    }

    /// Shows a short message in the tab status, then clears it.
    private func flashStatus(_ message: String) {
        writeOut(TerminalReport.status(.done, message: message))
        statusTimer?.cancel()
        let item = DispatchWorkItem { writeOut(TerminalReport.status(.clear)) }
        statusTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: item)
    }

    /// Re-measures the document and re-snapshots tiles without rendering again.
    private func retile() async {
        guard layout != nil, let height = try? await host.documentHeight() else { return }
        await applyLayout(contentCssHeight: height)
        await draw()
    }

    /// Starts a new set of tiles for a document height. The old tiles stay
    /// on screen until the next draw replaces them.
    private func applyLayout(contentCssHeight: Double) async {
        let cellHeight = Double(size.pixelHeight) / Double(size.rows)
        // Two thirds of a pane past the end, so the last lines can scroll up above a
        // docked iPad keyboard, which covers about half the pane in landscape (spike S8).
        // The layout covers the rows below the header.
        let newLayout = TileLayout(cellHeight: cellHeight, columns: size.columns, rows: size.rows - headerRows,
                                   pixelWidth: size.pixelWidth, documentPixelHeight: contentCssHeight * scale,
                                   overscrollRows: size.rows * 2 / 3)
        await host.setMinimumHeight(css: Double(newLayout.documentRows + 1) * cellHeight / scale)
        // The current tiles become stale. Ones that aren't on screen can go now.
        var deletes = ""
        for (index, _) in sentTiles {
            let id = idBase + UInt32(index)
            if placedTiles.contains(index) {
                staleIDs.insert(id)
            } else {
                deletes += forget(id)
            }
        }
        if !deletes.isEmpty { writeOut(deletes) }
        // The new range starts after the old layout's range, so the two never overlap.
        let oldSpan = UInt32((layout?.tileCount ?? 0) + 1)
        idBase = idBase > 4_000_000_000 ? 1 : idBase + oldSpan
        sentTiles.removeAll()
        placedTiles.removeAll()
        lastRecovery.removeAll()
        layout = newLayout
        scrollRow = newLayout.clampScroll(scrollRow)
    }

    /// Removes image `id` from the books and returns the command that frees it.
    private func forget(_ id: UInt32) -> String {
        storedBytes[id] = nil
        staleIDs.remove(id)
        return Kitty.delete(id: id).encoded
    }

    private var totalStoredBytes: Int { storedBytes.values.reduce(0, +) }

    /// Frees images until `bytes` more fit under the budget. Tiles of the
    /// current layout that aren't on screen go first, farthest from the view;
    /// then stale tiles. Tiles on screen in the current layout are never freed.
    private func makeRoom(for bytes: Int, keeping keep: Set<Int>) -> String {
        var commands = ""
        guard totalStoredBytes + bytes > imageBudget else { return commands }
        let center = placedTiles.isEmpty ? (keep.min() ?? 0) : (placedTiles.min()! + placedTiles.max()!) / 2
        let candidates = sentTiles.keys
            .filter { !keep.contains($0) && !placedTiles.contains($0) }
            .sorted { abs($0 - center) > abs($1 - center) }
        for index in candidates where totalStoredBytes + bytes > imageBudget {
            commands += forget(idBase + UInt32(index))
            sentTiles[index] = nil
        }
        for id in staleIDs.sorted() where totalStoredBytes + bytes > imageBudget {
            commands += forget(id)
        }
        return commands
    }

    private func draw() async {
        if picker != nil {
            drawPicker()
            return
        }
        if help != nil {
            drawHelp()
            return
        }
        if outline != nil {
            drawOutline()
            return
        }
        guard let layout else { return }
        let pieces = layout.pieces(scrollRow: scrollRow, paneRows: searchBar == nil ? nil : layout.rows - 1)
        let needed = Set(pieces.map(\.tile))
        // Snapshot missing tiles first, then send them in the same synchronized
        // frame as their placements, so a re-send never shows a blank.
        var transmits = ""
        for tile in needed.sorted() where sentTiles[tile] == nil {
            guard let command = await prepareTile(tile, keeping: needed) else { continue }
            transmits += command
            if needsRender || needsRetile || needsReload { writeOut(transmits); return }  // superseded
        }
        var frame = SyncOutput.begin + transmits
        if messageRows > 0 {
            frame += Control.eraseRows(messageRows)
            messageRows = 0
        }
        let top = headerRows
        if top > 0 { frame += header.render(columns: layout.columns, palette: palette) }
        var shown: Set<Int> = []
        for piece in pieces {
            guard let height = sentTiles[piece.tile] else { continue }
            let cropHeight = min(piece.cropHeight, height - piece.cropY)
            guard cropHeight > 0 else { continue }
            frame += Control.moveTo(row: top + piece.paneRow)
            frame += Kitty.place(id: idBase + UInt32(piece.tile), placement: 1,
                                 x: 0, y: piece.cropY, width: layout.pixelWidth, height: cropHeight,
                                 columns: layout.columns, rows: piece.rowCount, quiet: .errorsOnly).encoded
            shown.insert(piece.tile)
        }
        for tile in placedTiles.subtracting(shown) {
            frame += Kitty.deletePlacements(id: idBase + UInt32(tile)).encoded
        }
        // The new frame covers the pane, so the old layout's tiles can go.
        for id in staleIDs.sorted() {
            frame += forget(id)
        }
        // Rex for iPad shifts its view to keep the cursor (even a hidden one)
        // above a docked keyboard (spike S8). Row 1 means it never shifts, so
        // the top of the note stays in view and the overscroll reaches the end.
        if let searchBar {
            // The bar parks a visible cursor after the query, so the iPad keeps the bar above its keyboard.
            frame += searchBar.render(columns: layout.columns, row: top + layout.rows, palette: palette,
                                      count: searchResult.count, active: searchResult.active)
            searchBarDrawn = true
        } else {
            if searchBarDrawn {
                frame += Control.moveTo(row: top + layout.rows) + Control.eraseLine
                searchBarDrawn = false
            }
            frame += Control.cursorHide + Control.moveTo(row: 1)
        }
        frame += SyncOutput.end
        writeOut(frame)
        placedTiles = shown
        evictFarTiles(visible: shown)
    }

    /// Snapshots tile `index` and returns the commands that make room for it
    /// and store it. Returns nil if a newer layout replaced this one meanwhile.
    private func prepareTile(_ index: Int, keeping keep: Set<Int>) async -> String? {
        guard let layout, index < layout.tileCount else { return nil }
        let token = (generation, idBase)
        let tile = layout.tile(index)
        do {
            let image = try await host.snapshot(cssY: Double(tile.pixelTop) / scale,
                                                cssHeight: Double(tile.pixelHeight) / scale,
                                                pixelWidth: layout.pixelWidth)
            guard token == (generation, idBase) else { return nil }
            // Exactly the tile's size in pane pixels, whatever size the snapshot came back at.
            let width = layout.pixelWidth, height = tile.pixelHeight
            if image.width != width { log("snapshot came back \(image.width)x\(image.height), wanted \(width)x\(height)") }
            let bytes = width * height * 4
            let id = idBase + UInt32(index)
            var commands = makeRoom(for: bytes, keeping: keep.union([index]))
            let rgba = RGBA.pixels(of: image, width: width, height: height)
            commands += try transport.prepare(id: id, rgba: rgba, width: width, height: height).encoded
            sentTiles[index] = height
            storedBytes[id] = bytes
            return commands
        } catch {
            log("tile \(index) failed: \(error)")
            return nil
        }
    }

    private func sendTile(_ index: Int) async {
        if let command = await prepareTile(index, keeping: placedTiles) { writeOut(command) }
    }

    /// The next tile next to the visible ones that isn't on the terminal yet,
    /// if it fits in the budget without freeing anything.
    private func nextPrefetch() -> Int? {
        // Not while dragging: a prefetch snapshot would delay the next selection frame.
        guard let layout, !placedTiles.isEmpty, staleIDs.isEmpty, !gesture.isDragging,
              totalStoredBytes + layout.tileBytes <= imageBudget
        else { return nil }
        let first = placedTiles.min()!, last = placedTiles.max()!
        for candidate in [last + 1, first - 1] where candidate >= 0 && candidate < layout.tileCount {
            if sentTiles[candidate] == nil { return candidate }
        }
        return nil
    }

    /// Keeps the terminal's image memory small on long notes.
    private func evictFarTiles(visible: Set<Int>) {
        guard let first = visible.min(), let last = visible.max() else { return }
        let far = sentTiles.keys.filter { $0 < first - 2 || $0 > last + 2 }
        guard !far.isEmpty else { return }
        writeOut(far.map { forget(idBase + UInt32($0)) }.joined())
        for tile in far { sentTiles[tile] = nil }
    }

    // MARK: search

    private var palette: ObsidianPalette { theme == "dark" ? .dark : .light }

    /// Handles one event while the search bar is open. Returns false for
    /// events it leaves to the normal path (scrolling, clicks, terminal replies).
    private func handleSearchBar(_ event: InputEvent) -> Bool {
        guard var bar = searchBar else { return false }
        let outcome: SearchBar.Outcome
        switch event {
        case let .key(key):
            if key == .control("c") || key == .control("q") { quit() }
            outcome = bar.handle(key)
        case let .paste(text):
            outcome = bar.paste(text)
        default:
            return false
        }
        switch outcome {
        case .edited:
            searchBar = bar
            needsSearch = true
            redrawSearchBar()  // show the typed text now; the matches follow
        case .submit:
            searchBar = nil
            if bar.query.isEmpty { needsClearSearch = true }
            needsDraw = true
            if searchResult.count > 0 {
                flashStatus(SearchBar.status(count: searchResult.count, active: searchResult.active, query: bar.query))
            }
        case .cancel:
            searchBar = nil
            needsClearSearch = true
            needsDraw = true
        case .none:
            break
        }
        return true
    }

    /// Redraws just the bar, without waiting for the work loop.
    private func redrawSearchBar() {
        guard let searchBar, let layout else { return }
        writeOut(SyncOutput.begin + searchBar.render(columns: layout.columns, row: headerRows + layout.rows, palette: palette,
                                                     count: searchResult.count, active: searchResult.active)
                 + SyncOutput.end)
        searchBarDrawn = true
    }

    /// Highlights the matches for the bar's query (or the last query, after a re-render)
    /// and scrolls to the first one at or below the top of the pane.
    private func runSearch() async {
        guard let layout else { return }
        let query = searchBar?.query ?? searchQuery
        guard !query.isEmpty else { return await clearSearch() }
        do {
            searchResult = try await host.search(query, fromY: Double(layout.pixelY(row: scrollRow)) / scale)
        } catch {
            log("search failed: \(error)")
            return
        }
        searchQuery = query
        log("search \"\(query)\": \(searchResult.count) matches")
        revealMatch()
        await retile()
    }

    private func stepSearch(_ delta: Int) async {
        do {
            searchResult = try await host.searchStep(delta)
        } catch {
            log("search step failed: \(error)")
            return
        }
        guard searchResult.count > 0 else { return }
        revealMatch()
        log("search step \(delta): match \(searchResult.active + 1) of \(searchResult.count), row \(scrollRow)")
        flashStatus(SearchBar.status(count: searchResult.count, active: searchResult.active, query: searchQuery))
        await retile()
    }

    /// Scrolls so the current match is in view, a third of the way down the
    /// pane: above a docked iPad keyboard, which covers the bottom (spike S8).
    private func revealMatch() {
        guard let layout, searchResult.y >= 0 else { return }
        let row = Int(searchResult.y * scale / layout.cellHeight)
        let visibleRows = layout.rows - (searchBar == nil ? 0 : 1)
        let lastComfortable = scrollRow + max(1, visibleRows / 2)
        if row < scrollRow || row > lastComfortable {
            scrollRow = layout.clampScroll(row - visibleRows / 3)
        }
    }

    private func clearSearch() async {
        await host.clearSearch()
        searchQuery = ""
        searchResult = .none
        needsRetile = true
    }

    // MARK: outline

    /// Shows the headings in place of the note, with the current section selected.
    private func openOutline() async {
        guard let layout else { return }
        do {
            outlineHeadings = try await host.headings()
        } catch {
            log("headings failed: \(error)")
            return
        }
        // The section being read: the last heading at or above the top of the pane.
        // A jump rounds the scroll down, so the heading can sit up to a row below the top.
        let top = Double(layout.pixelY(row: scrollRow + 1))
        let current = outlineHeadings.lastIndex { $0.y * scale <= top } ?? 0
        var list = OutlineList(title: currentFile?.lastPathComponent ?? "",
                               items: outlineHeadings.map { .init(level: $0.level, text: $0.text) },
                               selected: current)
        list.reveal(rows: size.rows)
        outline = list
        log("outline: \(outlineHeadings.count) headings, current \(current)")
        drawOutline()
    }

    /// Hides the tiles (their images stay stored) and draws the list over the pane.
    private func drawOutline() {
        guard let outline else { return }
        var frame = SyncOutput.begin
        for tile in placedTiles { frame += Kitty.deletePlacements(id: idBase + UInt32(tile)).encoded }
        placedTiles.removeAll()
        frame += outline.render(columns: size.columns, rows: size.rows, palette: palette)
        frame += SyncOutput.end
        writeOut(frame)
        // Erase the text when the note comes back.
        messageRows = size.rows
    }

    private func closeOutline() {
        outline = nil
        needsDraw = true
    }

    private func jumpToHeading(_ index: Int) {
        guard let layout, index < outlineHeadings.count else { return closeOutline() }
        scrollRow = layout.clampScroll(Int(outlineHeadings[index].y * scale / layout.cellHeight))
        log("outline jump to \(outlineHeadings[index].text)")
        closeOutline()
    }

    /// Handles one event while the outline is open. Returns false for events
    /// it leaves to the normal path (terminal replies).
    private func handleOutline(_ event: InputEvent) -> Bool {
        guard var list = outline else { return false }
        let rows = size.rows
        let page = OutlineList.listRows(rows)
        switch event {
        case let .key(key):
            // When a key changes here, update KeyHelp (and docs/usage.md) to match.
            switch key {
            case .control("c"), .control("q"): quit()
            case .character("?"): openHelp(); return true
            case .escape, .character("o"), .character("q"): closeOutline(); return true
            case .enter, .character("l"): jumpToHeading(list.selected); return true
            case .character("j"), .down, .control("n"), .tab: list.move(1, rows: rows)
            case .character("k"), .up, .control("p"): list.move(-1, rows: rows)
            case .character(" "), .pageDown, .control("f"), .control("d"): list.move(page, rows: rows)
            case .character("b"), .pageUp, .control("b"), .control("u"): list.move(-page, rows: rows)
            case .character("g"), .home: list.select(0, rows: rows)
            case .character("G"), .end: list.select(list.items.count - 1, rows: rows)
            default: return true
            }
        case let .wheel(lines, _, _):
            list.move(lines, rows: rows)
        case .mouse, .drag:
            // A tap on a heading jumps to it; a tap anywhere else closes the list.
            guard case let .click(_, y, _)? = gesture.handle(event, scrollPixels: 0) else { return true }
            let cellHeight = Double(size.pixelHeight) / Double(max(1, rows))
            let row = Int(Double(y) / cellHeight) + 1
            if let index = list.item(atRow: row, rows: rows) { jumpToHeading(index) } else { closeOutline() }
            return true
        case .paste:
            return true
        case .kittyReply, .backgroundColor:
            return false
        }
        if list != outline {
            outline = list
            drawOutline()
        }
        return true
    }

    // MARK: help

    private func openHelp() {
        help = HelpScreen(title: "Keys · Rexidian \(Rexidian.configuration.version)")
        log("help")
        drawHelp()
    }

    /// Hides the tiles (their images stay stored) and draws the key list over the pane.
    private func drawHelp() {
        guard var screen = help else { return }
        screen.clamp(rows: size.rows, columns: size.columns)  // after a resize
        help = screen
        var frame = SyncOutput.begin
        for tile in placedTiles { frame += Kitty.deletePlacements(id: idBase + UInt32(tile)).encoded }
        placedTiles.removeAll()
        searchBarDrawn = false  // every row is painted over
        frame += Control.cursorHide + screen.render(columns: size.columns, rows: size.rows, palette: palette)
        frame += SyncOutput.end
        writeOut(frame)
        // Erase the text when the note comes back.
        messageRows = size.rows
    }

    private func closeHelp() {
        help = nil
        needsDraw = true  // the outline, if it was open, or the note
    }

    /// Handles one event while the help is open. Returns false for events it
    /// leaves to the normal path (terminal replies).
    private func handleHelp(_ event: InputEvent) -> Bool {
        guard var screen = help else { return false }
        switch event {
        case let .key(key):
            if key == .control("c") || key == .control("q") { quit() }
            switch screen.handle(key, rows: size.rows, columns: size.columns) {
            case .close: closeHelp(); return true
            case .scrolled: help = screen; drawHelp()
            case .none: break
            }
        case let .wheel(lines, _, _):
            screen.scroll(lines, rows: size.rows, columns: size.columns)
            help = screen
            drawHelp()
        case .mouse, .drag:
            // A click or tap anywhere closes it.
            if case .click? = gesture.handle(event, scrollPixels: 0) { closeHelp() }
        case .paste:
            break
        case .kittyReply, .backgroundColor:
            return false
        }
        return true
    }

    // MARK: picker

    /// Shows the picker over the pane, listing `base`.
    private func openPicker(base: URL) {
        completer = PathCompleter(base: base)
        picker = PathPicker()
        log("picker at \(base.path), pane \(size.columns)x\(size.rows)@\(size.pixelWidth)x\(size.pixelHeight)")
        refreshPicker()
    }

    private func closePicker() {
        picker = nil
        completer = nil
        pickerMatches = []
        writeOut(Control.cursorHide)
    }

    /// Finds the matches for the picker's text and draws it.
    private func refreshPicker(keepSelection: Bool = false) {
        guard var p = picker, let completer else { return }
        if completer.needsSearchIndex(for: p.text) {
            p.emptyText = "Searching…"
            buildSearchIndex(completer)
        } else {
            p.emptyText = "No matches"
        }
        pickerMatches = completer.matches(for: p.text)
        p.update(items: pickerMatches.map { .init(name: $0.name, detail: $0.detail, isFolder: $0.isFolder) },
                 keepSelection: keepSelection)
        picker = p
        drawPicker()
    }

    /// Lists the notes below the picker's folder off the main thread, then shows the matches.
    private func buildSearchIndex(_ completer: PathCompleter) {
        guard indexingFor !== completer else { return }
        indexingFor = completer
        let base = completer.base
        let started = Date()
        Task {
            let notes = await Task.detached { PathCompleter.listNotes(under: base) }.value
            completer.setSearchIndex(notes)
            if indexingFor === completer { indexingFor = nil }
            log("search index: \(notes.count) notes in \(Int(Date().timeIntervalSince(started) * 1000)) ms")
            if self.completer === completer { refreshPicker(keepSelection: true) }
        }
    }

    /// Hides the tiles (their images stay stored) and draws the picker over the pane.
    private func drawPicker() {
        guard let picker else { return }
        var frame = SyncOutput.begin
        for tile in placedTiles { frame += Kitty.deletePlacements(id: idBase + UInt32(tile)).encoded }
        placedTiles.removeAll()
        searchBarDrawn = false  // every row is painted over
        frame += picker.render(columns: size.columns, rows: size.rows, palette: palette)
        frame += SyncOutput.end
        writeOut(frame)
        // Erase the text when the note comes back.
        messageRows = size.rows
    }

    /// Handles one event while the picker is open. Returns false for events
    /// it leaves to the normal path (terminal replies).
    private func handlePicker(_ event: InputEvent) -> Bool {
        guard var p = picker else { return false }
        let rows = size.rows
        switch event {
        case let .key(key):
            if key == .control("c") || key == .control("q") { quit() }
            let outcome = p.handle(key, rows: rows)
            picker = p
            apply(outcome)
        case let .paste(text):
            let outcome = p.paste(text)
            picker = p
            apply(outcome)
        case let .wheel(lines, _, _):
            p.move(lines, rows: rows)
            picker = p
            drawPicker()
        case .mouse, .drag:
            // A tap on a row opens it, as Enter does.
            guard case let .click(_, y, _)? = gesture.handle(event, scrollPixels: 0) else { return true }
            let cellHeight = Double(size.pixelHeight) / Double(max(1, rows))
            let row = Int(Double(y) / cellHeight) + 1
            let index = p.item(atRow: row, rows: rows)
            log("picker click y \(y) px -> row \(row) -> item \(index.map(String.init) ?? "none")")
            if let index { apply(.accept(index)) }
        case .kittyReply, .backgroundColor:
            return false
        }
        return true
    }

    private func apply(_ outcome: PathPicker.Outcome) {
        switch outcome {
        case .edited:
            refreshPicker()
        case .moved:
            drawPicker()
        case let .complete(index):
            complete(index)
        case let .accept(index?):
            guard index < pickerMatches.count else { return }
            if pickerMatches[index].isFolder { complete(index) } else { pick(pickerMatches[index].url) }
        case .accept(nil):
            guard let completer, var p = picker else { return }
            let url = completer.expand(p.text)
            if let note = PathCompleter.resolveNote(url) {
                pick(note)
            } else {
                p.message = "Can't open \(p.text.isEmpty ? url.path : p.text)"
                picker = p
                drawPicker()
            }
        case .cancel:
            // With no note to go back to, Esc leaves, like q.
            if currentFile == nil { quit() }
            closePicker()
            needsDraw = true
        case .none:
            break
        }
    }

    /// Puts match `index`'s completion in the input: a folder lists its contents.
    private func complete(_ index: Int) {
        guard index < pickerMatches.count else { return }
        picker?.setText(pickerMatches[index].completion)
        refreshPicker()
    }

    /// Opens a note picked in the picker. Over a note, the note goes on the back stack.
    private func pick(_ url: URL) {
        let url = url.standardizedFileURL
        let hadNote = currentFile != nil
        closePicker()
        if url == currentFile?.standardizedFileURL {
            needsDraw = true
            return
        }
        if !hadNote {
            writeOut(Control.eraseRows(size.rows))
            messageRows = 0
            showMessage("Opening \(url.lastPathComponent)…")
        }
        open(url, fragment: nil, recordHistory: hadNote)
    }

    // MARK: text messages

    /// Shows a line of text before the first image appears. It's erased line
    /// by line when the first frame is drawn.
    private func showMessage(_ text: String) {
        let clipped = String(text.prefix(max(1, size.columns - 2)))
        writeOut(Control.moveTo(row: 1) + Control.eraseLine + " " + clipped)
        messageRows = max(messageRows, 1)
    }

    private func log(_ message: String) {
        guard let url = options.logURL else { return }
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(to: url, atomically: false, encoding: .utf8)
        }
    }
}
