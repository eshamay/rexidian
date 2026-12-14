import Foundation

/// The `?` screen: every key and gesture, drawn in text rows over the pane.
/// Row 1 is the title, the last row a hint, and the rows between scroll
/// through the sections of `KeyHelp`.
///
/// Wide panes show the keys in a column on the left and the action beside
/// them, wrapped at word boundaries. Below `stackBelow` columns each entry
/// stacks: the keys on one line and the action indented under them.
public struct HelpScreen: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable { case scrolled, close, none }

    /// One laid-out content row.
    enum Line: Equatable {
        case section(String)
        case blank
        /// Keys (or "" on a wrapped continuation) and the action beside them.
        case row(keys: String, action: String)
        case stackedKeys(String)
        case stackedAction(String)
    }

    static let indent = 3
    static let gap = 2
    static let stackBelow = 40
    static let hint = " ↑↓ scroll · ?, Esc, q, or tap: close"

    public var title: String
    public let sections: [KeyHelp.Section]
    /// Index of the first content line shown.
    public private(set) var top = 0

    public init(title: String, sections: [KeyHelp.Section] = KeyHelp.sections) {
        self.title = title
        self.sections = sections
    }

    // MARK: layout

    /// Content rows in a pane of `rows` rows: all but the title and (from 3 rows) the hint.
    static func contentRows(_ rows: Int) -> Int { max(0, rows - 1 - (rows >= 3 ? 1 : 0)) }

    /// Width of the key column in a pane `columns` wide (0 when entries stack).
    func keyWidth(columns: Int) -> Int {
        guard columns >= Self.stackBelow else { return 0 }
        let longest = sections.flatMap(\.entries).map(\.keys.count).max() ?? 0
        return min(longest, columns * 2 / 5)
    }

    /// The content laid out for a pane `columns` wide.
    func lines(columns: Int) -> [Line] {
        let keyWidth = keyWidth(columns: columns)
        var out: [Line] = []
        for (i, section) in sections.enumerated() {
            if i > 0 { out.append(.blank) }
            out.append(.section(section.title))
            for entry in section.entries {
                if keyWidth > 0 {
                    let actionWidth = columns - Self.indent - keyWidth - Self.gap - 1
                    let keys = Self.wrap(entry.keys, width: keyWidth)
                    let action = Self.wrap(entry.action, width: actionWidth)
                    for n in 0..<max(keys.count, action.count) {
                        out.append(.row(keys: n < keys.count ? keys[n] : "", action: n < action.count ? action[n] : ""))
                    }
                } else {
                    for line in Self.wrap(entry.keys, width: columns - Self.indent - 1) { out.append(.stackedKeys(line)) }
                    for line in Self.wrap(entry.action, width: columns - Self.indent - 3) { out.append(.stackedAction(line)) }
                }
            }
        }
        return out
    }

    /// Splits `text` into lines at most `width` cells long, breaking at
    /// spaces. A word longer than the width is cut.
    static func wrap(_ text: String, width: Int) -> [String] {
        let width = max(1, width)
        var lines: [String] = []
        var current = ""
        for word in text.split(separator: " ", omittingEmptySubsequences: true) {
            var word = String(word)
            if !current.isEmpty, current.count + 1 + word.count <= width {
                current += " " + word
                continue
            }
            if !current.isEmpty { lines.append(current); current = "" }
            while word.count > width {
                lines.append(String(word.prefix(width)))
                word = String(word.dropFirst(width))
            }
            current = word
        }
        if !current.isEmpty || lines.isEmpty { lines.append(current) }
        return lines
    }

    // MARK: input

    func maxTop(rows: Int, columns: Int) -> Int {
        max(0, lines(columns: columns).count - Self.contentRows(rows))
    }

    public mutating func scroll(_ delta: Int, rows: Int, columns: Int) {
        top = min(max(0, top + delta), maxTop(rows: rows, columns: columns))
    }

    /// Keeps the scroll position in range after a resize.
    public mutating func clamp(rows: Int, columns: Int) { scroll(0, rows: rows, columns: columns) }

    public mutating func handle(_ key: Key, rows: Int, columns: Int) -> Outcome {
        let page = max(1, Self.contentRows(rows) - 1)
        let before = top
        switch key {
        case .character("?"), .character("q"), .escape:
            return .close
        case .character("j"), .down, .control("n"), .control("e"), .enter:
            scroll(1, rows: rows, columns: columns)
        case .character("k"), .up, .control("p"), .control("y"):
            scroll(-1, rows: rows, columns: columns)
        case .character(" "), .pageDown, .control("f"):
            scroll(page, rows: rows, columns: columns)
        case .character("b"), .pageUp, .control("b"):
            scroll(-page, rows: rows, columns: columns)
        case .character("d"), .control("d"):
            scroll(max(1, page / 2), rows: rows, columns: columns)
        case .character("u"), .control("u"):
            scroll(-max(1, page / 2), rows: rows, columns: columns)
        case .character("g"), .home:
            top = 0
        case .character("G"), .end:
            top = maxTop(rows: rows, columns: columns)
        default:
            return .none
        }
        return top == before ? .none : .scrolled
    }

    // MARK: drawing

    /// The whole screen as terminal output. Every row is moved to and painted
    /// over, never cleared with ED 2, which deletes stored kitty images. The
    /// cursor ends on row 1, where Rex for iPad never shifts its view (spike S8).
    public func render(columns: Int, rows: Int, palette: ObsidianPalette) -> String {
        guard columns > 0, rows > 0 else { return "" }
        let bold = "\u{1B}[1m", reset = "\u{1B}[0m"
        let bg = palette.background
        let muted = TextRow.sgr(fg: palette.muted, bg: bg)
        let text = TextRow.sgr(fg: palette.text, bg: bg)
        let keyWidth = keyWidth(columns: columns)
        let all = lines(columns: columns)
        let pad = String(repeating: " ", count: Self.indent)

        var out = ""
        /// Draws pane row `row` from (text, style) pieces, cut and padded to exactly `columns` cells.
        func draw(_ row: Int, _ pieces: [(String, String)]) {
            out += Control.moveTo(row: row)
            var left = columns
            for (piece, style) in pieces where left > 0 {
                let cut = String(TextRow.clean(piece).prefix(left))
                out += style + cut + reset
                left -= cut.count
            }
            if left > 0 { out += text + String(repeating: " ", count: left) + reset }
        }

        draw(1, [(" " + title, muted + bold)])
        for i in 0..<Self.contentRows(rows) {
            let index = top + i
            guard index < all.count else { draw(i + 2, []); continue }
            switch all[index] {
            case let .section(title):
                draw(i + 2, [(" " + title, muted + bold)])
            case .blank:
                draw(i + 2, [])
            case let .row(keys, action):
                draw(i + 2, [(pad, text), (TextRow.fit(keys, keyWidth), text + bold),
                             (String(repeating: " ", count: Self.gap) + action, text)])
            case let .stackedKeys(keys):
                draw(i + 2, [(pad, text), (keys, text + bold)])
            case let .stackedAction(action):
                draw(i + 2, [(pad + "  " + action, text)])
            }
        }
        if rows >= 3 { draw(rows, [(Self.hint, muted)]) }
        return out + Control.moveTo(row: 1)
    }
}
