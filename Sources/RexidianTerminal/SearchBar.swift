import Foundation

/// The in-page search input, drawn on the pane's bottom row while it's open:
/// `/query` on the left, the match count on the right.
///
/// The cursor is shown and parked after the query while the bar is open.
/// Rex for iPad shifts its view to keep the cursor above a docked keyboard
/// (spike S8), so the bar stays in view while typing there.
public struct SearchBar: Equatable, Sendable {
    public enum Outcome: Equatable, Sendable {
        /// The query changed; search again.
        case edited
        /// Enter: close the bar and keep the matches.
        case submit
        /// Esc, or Backspace on an empty query: close the bar and clear the matches.
        case cancel
        /// Nothing to do.
        case none
    }

    public private(set) var query: String

    public init(query: String = "") {
        self.query = query
    }

    public mutating func handle(_ key: Key) -> Outcome {
        // When a key changes here, update KeyHelp (and docs/usage.md) to match.
        switch key {
        case let .character(c):
            query.append(c)
            return .edited
        case .backspace:
            guard !query.isEmpty else { return .cancel }
            query.removeLast()
            return .edited
        case .control("u"):
            guard !query.isEmpty else { return .none }
            query = ""
            return .edited
        case .control("w"):
            // Delete the last word, as in a shell.
            guard !query.isEmpty else { return .none }
            while query.last == " " { query.removeLast() }
            while let last = query.last, last != " " { query.removeLast() }
            return .edited
        case .enter:
            return .submit
        case .escape:
            return .cancel
        default:
            return .none
        }
    }

    /// A paste goes into the query, on one line.
    public mutating func paste(_ text: String) -> Outcome {
        let line = TextRow.clean(text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: ""))
        guard !line.isEmpty else { return .none }
        query += line
        return .edited
    }

    /// Text for the right side of the bar: "3 of 12", "No matches", or nothing for an empty query.
    public static func status(count: Int, active: Int, query: String) -> String {
        if query.isEmpty { return "" }
        if count == 0 { return "No matches" }
        return "\(active + 1) of \(count)\(count >= 1000 ? "+" : "")"
    }

    /// The bar on pane `row`, then the cursor shown just after the query.
    public func render(columns: Int, row: Int, palette: ObsidianPalette, count: Int, active: Int) -> String {
        let status = Self.status(count: count, active: active, query: query)
        let right = status.isEmpty ? "" : status + " "
        let leftWidth = max(1, columns - right.count)
        // Keep the end of a long query in view, where the typing happens.
        var shown = "/" + TextRow.clean(query)
        if shown.count > leftWidth - 1 { shown = "…" + shown.suffix(max(0, leftWidth - 2)) }
        let left = TextRow.fit(shown, leftWidth)
        let cursorColumn = min(columns, shown.count + 1)
        return Control.moveTo(row: row) + TextRow.sgr(fg: palette.text, bg: palette.background) + left
            + TextRow.sgr(fg: palette.muted, bg: palette.background) + right + "\u{1B}[0m"
            + Control.moveTo(row: row, column: cursorColumn) + Control.cursorShow
    }
}
