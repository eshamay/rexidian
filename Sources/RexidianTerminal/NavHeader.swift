import Foundation

/// The header on the pane's top row, like Obsidian's view header: back and
/// forward arrows on the left, the note's name in the middle, and `?` (the
/// key list) on the right.
///
/// The note is drawn as kitty images, which cover terminal text, so the header
/// gets a row of its own and the note starts on row 2.
public struct NavHeader: Equatable, Sendable {
    public enum Hit: Equatable, Sendable { case back, forward, help }

    /// Rows the header takes at the top of the pane.
    public static let rows = 1
    /// Columns each arrow takes, including its padding: wide enough to tap on the iPad.
    static let buttonWidth = 3

    public var canGoBack: Bool
    public var canGoForward: Bool
    public var title: String

    public init(canGoBack: Bool, canGoForward: Bool, title: String) {
        self.canGoBack = canGoBack
        self.canGoForward = canGoForward
        self.title = title
    }

    /// Narrower panes have no title and no `?` button, only the arrows.
    static func hasHelpButton(columns: Int) -> Bool { columns >= 4 * buttonWidth + 4 }

    /// The button at a 1-based column of a pane `columns` wide, if any.
    public static func hit(column: Int, columns: Int) -> Hit? {
        switch column {
        case 1...buttonWidth: return .back
        case (buttonWidth + 1)...(2 * buttonWidth): return .forward
        case (columns - buttonWidth + 1)...columns where hasHelpButton(columns: columns): return .help
        default: return nil
        }
    }

    /// The title centered in the columns the arrows leave, with the same
    /// margin on the right, so it sits in the middle of the pane. Empty when
    /// fewer than 4 columns are left.
    static func titleCells(_ title: String, columns: Int) -> String {
        let width = columns - 4 * buttonWidth
        guard width >= 4 else { return String(repeating: " ", count: max(0, columns - 2 * buttonWidth)) }
        let clean = TextRow.clean(title)
        let body: String
        if clean.count < width {
            let left = (width - clean.count) / 2
            body = String(repeating: " ", count: left) + TextRow.fit(clean, width - left)
        } else {
            body = TextRow.fit(clean, width)
        }
        // The right margin matches the arrows, so the title is centered; `?` goes in its last cells.
        return body + String(repeating: " ", count: buttonWidth)
    }

    /// Draws the header on row 1, exactly `columns` cells wide. Leaves the cursor on row 1.
    public func render(columns: Int, palette: ObsidianPalette) -> String {
        guard columns > 0 else { return "" }
        // Obsidian draws the arrows and the title in --text-muted, and a
        // disabled arrow at 40% opacity.
        func color(_ on: Bool) -> String {
            TextRow.sgr(fg: on ? palette.muted : palette.disabled, bg: palette.background)
        }
        // (text, sgr) pieces, cut to the pane's width.
        let pieces: [(String, String)] = [
            (" ← ", color(canGoBack)),
            (" → ", color(canGoForward)),
            (Self.titleCells(title, columns: columns), TextRow.sgr(fg: palette.muted, bg: palette.background)),
            (Self.hasHelpButton(columns: columns) ? " ? " : "", color(true)),
        ]
        var out = Control.moveTo(row: 1)
        var left = columns
        for (text, sgr) in pieces where left > 0 {
            let cut = String(text.prefix(left))
            out += sgr + cut
            left -= cut.count
        }
        return out + "\u{1B}[0m"
    }
}
