import Foundation

/// The note's headings as a list drawn in text rows over the pane: a title
/// row, the headings indented by level, and a hint row. Arrow keys or taps
/// pick one. Rex for iPad gives only taps and scroll events (spike S7), so
/// everything works with those.
///
/// Rows are 1-based pane rows. With `rows` pane rows, row 1 is the title,
/// rows 2...rows-1 list headings, and the last row is the hint.
public struct OutlineList: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public var level: Int
        public var text: String
        public init(level: Int, text: String) {
            self.level = level
            self.text = text
        }
    }

    public typealias Palette = ObsidianPalette

    public var title: String
    public private(set) var items: [Item]
    private var list: ListSelection
    public var selected: Int { list.selected }
    /// Index of the first item shown.
    public var top: Int { list.top }

    public init(title: String, items: [Item], selected: Int = 0) {
        self.title = title
        self.items = items
        list = ListSelection(count: items.count, selected: selected)
    }

    /// Heading rows that fit in a pane of `rows` rows.
    public static func listRows(_ rows: Int) -> Int { max(1, rows - 2) }

    /// Replaces the headings (after a re-render), keeping the selection where it was if it still exists.
    public mutating func update(items: [Item]) {
        self.items = items
        list.update(count: items.count)
    }

    /// Moves the selection by `delta` and scrolls so it stays visible.
    public mutating func move(_ delta: Int, rows: Int) {
        list.move(delta, visible: Self.listRows(rows))
    }

    public mutating func select(_ index: Int, rows: Int) {
        list.select(index, visible: Self.listRows(rows))
    }

    /// Scrolls just enough to show the selection.
    public mutating func reveal(rows: Int) {
        list.reveal(visible: Self.listRows(rows))
    }

    /// The item drawn at pane `row`, if any.
    public func item(atRow row: Int, rows: Int) -> Int? {
        list.index(atListRow: row - 2, visible: Self.listRows(rows))
    }

    /// The text of each pane row, already padded or cut to `columns` cells.
    /// Characters count as one cell each; wide characters may overflow.
    public func lines(columns: Int, rows: Int) -> [String] {
        let visible = Self.listRows(rows)
        var out = [TextRow.fit(" Outline · \(title)", columns)]
        let minLevel = items.map(\.level).min() ?? 1
        for i in 0..<visible {
            let index = top + i
            if items.isEmpty && i == 0 {
                out.append(TextRow.fit("   No headings in this note", columns))
            } else if index < items.count {
                let item = items[index]
                let indent = String(repeating: "  ", count: max(0, item.level - minLevel))
                out.append(TextRow.fit("   " + indent + item.text, columns))
            } else {
                out.append(TextRow.fit("", columns))
            }
        }
        if rows >= 3 {
            out.append(TextRow.fit(" ↑↓ move · Enter or tap: jump · Esc: close", columns))
        }
        return Array(out.prefix(max(1, rows)))
    }

    /// The whole list as terminal output: every row moved to, erased, and
    /// painted in `palette`. Never uses ED 2, which deletes stored kitty images.
    public func render(columns: Int, rows: Int, palette: Palette) -> String {
        let all = lines(columns: columns, rows: rows)
        var out = ""
        for (i, line) in all.enumerated() {
            let row = i + 1
            let isItem = item(atRow: row, rows: rows) != nil
            let isHeaderOrHint = row == 1 || (rows >= 3 && row == all.count)
            let bg = isItem && item(atRow: row, rows: rows) == selected ? palette.selected : palette.background
            let fg = isHeaderOrHint ? palette.muted : palette.text
            out += Control.moveTo(row: row) + TextRow.sgr(fg: fg, bg: bg) + (row == 1 ? "\u{1B}[1m" : "")
                + line + "\u{1B}[0m"
        }
        // Rex for iPad scrolls the screen to keep the cursor above a docked
        // keyboard, even with the cursor hidden. Leaving it on the hint row
        // pushed the list up off screen, so it goes on the selected row.
        return out + Control.moveTo(row: selectedRow(rows: rows))
    }

    /// Pane row of the selected heading (row 2 when the list is empty).
    public func selectedRow(rows: Int) -> Int {
        guard !items.isEmpty else { return min(2, max(1, rows)) }
        return min(max(1, rows), selected - top + 2)
    }
}
