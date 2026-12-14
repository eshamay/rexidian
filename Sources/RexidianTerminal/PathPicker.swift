import Foundation

/// The file picker drawn in text rows over the pane: a text input on row 1,
/// a rule on row 2, the matching folders and notes below it, and a hint on
/// the last row. The viewer fills in the matches after each edit.
///
/// The cursor is parked after the text on row 1. Rex for iPad shifts its view
/// to keep the cursor above a docked keyboard (spike S8); on row 1 it never
/// shifts, so the input and the top of the list stay in view.
public struct PathPicker: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public var name: String
        public var detail: String
        public var isFolder: Bool
        public init(name: String, detail: String = "", isFolder: Bool) {
            self.name = name
            self.detail = detail
            self.isFolder = isFolder
        }
    }

    public enum Outcome: Equatable, Sendable {
        /// The text changed; find the matches again.
        case edited
        /// The selection moved; draw again.
        case moved
        /// Tab on item `index`.
        case complete(Int)
        /// Enter on item `index`, or on the typed text when nothing matches.
        case accept(Int?)
        /// Esc.
        case cancel
        case none
    }

    static let label = " Open: "
    static let hint = " Tab: complete · Enter: open · Esc: close"

    public private(set) var text: String
    public private(set) var items: [Item] = []
    private var list = ListSelection(count: 0)
    /// Shown on the hint row instead of the hint, e.g. "Can't open …". Cleared by the next edit.
    public var message: String?
    /// Shown in the list when there are no items.
    public var emptyText = "No matches"

    public init(text: String = "") {
        self.text = text
    }

    public var selected: Int { list.selected }

    /// List rows in a pane of `rows` rows: all but the input, the rule, and the hint.
    public static func listRows(_ rows: Int) -> Int { max(1, rows - 3) }

    public mutating func handle(_ key: Key, rows: Int) -> Outcome {
        let visible = Self.listRows(rows)
        // When a key changes here, update KeyHelp (and docs/usage.md) to match.
        switch key {
        case let .character(c):
            text.append(c)
            return edited()
        case .backspace:
            guard !text.isEmpty else { return .none }
            text.removeLast()
            return edited()
        case .control("u"):
            guard !text.isEmpty else { return .none }
            text = ""
            return edited()
        case .control("w"):
            guard !text.isEmpty else { return .none }
            text = Self.droppingLastPathPart(text)
            return edited()
        case .up, .control("p"):
            list.move(-1, visible: visible); return .moved
        case .down, .control("n"):
            list.move(1, visible: visible); return .moved
        case .pageUp:
            list.move(-visible, visible: visible); return .moved
        case .pageDown:
            list.move(visible, visible: visible); return .moved
        case .tab:
            return items.isEmpty ? .none : .complete(list.selected)
        case .enter:
            return .accept(items.isEmpty ? nil : list.selected)
        case .escape:
            return .cancel
        default:
            return .none
        }
    }

    private mutating func edited() -> Outcome {
        message = nil
        return .edited
    }

    /// A paste goes into the text, on one line.
    public mutating func paste(_ pasted: String) -> Outcome {
        let line = TextRow.clean(pasted.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: " "))
        guard !line.isEmpty else { return .none }
        text += line
        return edited()
    }

    /// Replaces the text (after a completion).
    public mutating func setText(_ newText: String) {
        text = newText
        message = nil
    }

    /// "/tmp/rex" -> "/tmp/", "/tmp/rexidian-check/" -> "/tmp/", "notes" -> "".
    static func droppingLastPathPart(_ text: String) -> String {
        var t = text
        if t.hasSuffix("/") { t.removeLast() }
        while let last = t.last, last != "/" { t.removeLast() }
        return t
    }

    /// Replaces the matches. After an edit the selection goes back to the first one.
    public mutating func update(items: [Item], keepSelection: Bool = false) {
        self.items = items
        if keepSelection {
            list.update(count: items.count)
        } else {
            list = ListSelection(count: items.count)
        }
    }

    /// Moves the selection by `delta` (mouse wheel).
    public mutating func move(_ delta: Int, rows: Int) {
        list.move(delta, visible: Self.listRows(rows))
    }

    /// The item drawn at pane `row`, if any.
    public func item(atRow row: Int, rows: Int) -> Int? {
        list.index(atListRow: row - 3, visible: Self.listRows(rows))
    }

    /// The text on row 1 after the label, cut from the left to fit, and the cursor column after it.
    func inputLine(columns: Int) -> (text: String, cursorColumn: Int) {
        let room = max(1, columns - Self.label.count - 1)
        let clean = TextRow.clean(text)
        let shown = clean.count > room ? "…" + clean.suffix(max(0, room - 1)) : clean
        return (shown, min(columns, Self.label.count + shown.count + 1))
    }

    /// One list row: the name on the left, the detail right-aligned, exactly `columns` cells.
    static func itemLine(_ item: Item, columns: Int) -> (left: String, right: String) {
        let detail = TextRow.clean(item.detail)
        let maxDetail = columns / 3
        let right = detail.isEmpty || maxDetail < 4 ? "" :
            (detail.count > maxDetail ? "…" + detail.suffix(maxDetail - 1) : detail) + " "
        let left = TextRow.fit("   " + item.name, max(0, columns - right.count))
        return (left, right)
    }

    /// The whole picker as terminal output. Every row is moved to and painted
    /// over, never cleared with ED 2, which deletes stored kitty images.
    public func render(columns: Int, rows: Int, palette: ObsidianPalette) -> String {
        guard columns > 0, rows > 0 else { return "" }
        var out = ""
        func row(_ n: Int, _ pieces: [(String, (UInt8, UInt8, UInt8), (UInt8, UInt8, UInt8))]) {
            guard n <= rows else { return }
            out += Control.moveTo(row: n)
            for (text, fg, bg) in pieces { out += TextRow.sgr(fg: fg, bg: bg) + text }
            out += "\u{1B}[0m"
        }
        let bg = palette.background
        let input = inputLine(columns: columns)
        let label = String(Self.label.prefix(columns))
        row(1, [(label, palette.muted, bg),
                (TextRow.fit(input.text, max(0, columns - label.count)), palette.text, bg)])
        row(2, [(String(repeating: "─", count: columns), palette.disabled, bg)])
        let visible = Self.listRows(rows)
        for i in 0..<visible {
            let paneRow = i + 3
            guard paneRow <= rows - (rows >= 4 ? 1 : 0) else { break }
            if items.isEmpty {
                row(paneRow, [(TextRow.fit(i == 0 ? "   " + emptyText : "", columns), palette.muted, bg)])
            } else if let index = list.index(atListRow: i, visible: visible) {
                let line = Self.itemLine(items[index], columns: columns)
                let rowBG = index == list.selected ? palette.selected : bg
                row(paneRow, [(line.left, palette.text, rowBG), (line.right, palette.muted, rowBG)])
            } else {
                row(paneRow, [(TextRow.fit("", columns), palette.text, bg)])
            }
        }
        if rows >= 4 {
            row(rows, [(TextRow.fit(message.map { " " + $0 } ?? Self.hint, columns), palette.muted, bg)])
        }
        return out + Control.moveTo(row: 1, column: input.cursorColumn) + Control.cursorShow
    }
}
