import Testing
@testable import RexidianTerminal

@Suite struct PathPickerTests {
    let items = (0..<10).map { PathPicker.Item(name: "note\($0).md", detail: "sub", isFolder: $0 < 2) }

    /// Visible text of each pane row, escape sequences removed.
    static func rows(_ s: String) -> [Int: String] {
        var out: [Int: String] = [:]
        var row = 0
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "\u{1B}" {
                var j = s.index(i, offsetBy: 2)
                while j < s.endIndex, !("@"..."~").contains(s[j]) { j = s.index(after: j) }
                let seq = String(s[s.index(i, offsetBy: 2)..<j])
                if j < s.endIndex, s[j] == "H", let r = Int(seq.split(separator: ";").first ?? "") { row = r }
                i = j < s.endIndex ? s.index(after: j) : j
            } else {
                out[row, default: ""].append(s[i])
                i = s.index(after: i)
            }
        }
        return out
    }

    @Test func typingEditsAndClearsTheMessage() {
        var p = PathPicker()
        p.message = "Can't open x"
        #expect(p.handle(.character("/"), rows: 10) == .edited)
        #expect(p.handle(.character("t"), rows: 10) == .edited)
        #expect(p.text == "/t")
        #expect(p.message == nil)
        #expect(p.handle(.backspace, rows: 10) == .edited)
        #expect(p.text == "/")
        #expect(p.handle(.control("u"), rows: 10) == .edited)
        #expect(p.handle(.backspace, rows: 10) == .none)
    }

    @Test func controlWDeletesTheLastPathPart() {
        #expect(PathPicker.droppingLastPathPart("/tmp/rex") == "/tmp/")
        #expect(PathPicker.droppingLastPathPart("/tmp/rexidian-check/") == "/tmp/")
        #expect(PathPicker.droppingLastPathPart("/tmp/") == "/")
        #expect(PathPicker.droppingLastPathPart("notes") == "")
        var p = PathPicker(text: "~/notes/a")
        #expect(p.handle(.control("w"), rows: 10) == .edited)
        #expect(p.text == "~/notes/")
    }

    @Test func tabEnterAndEscape() {
        var p = PathPicker()
        #expect(p.handle(.tab, rows: 10) == .none)
        #expect(p.handle(.enter, rows: 10) == .accept(nil))
        p.update(items: items)
        #expect(p.handle(.down, rows: 10) == .moved)
        #expect(p.handle(.tab, rows: 10) == .complete(1))
        #expect(p.handle(.enter, rows: 10) == .accept(1))
        #expect(p.handle(.escape, rows: 10) == .cancel)
    }

    @Test func updateResetsOrKeepsTheSelection() {
        var p = PathPicker()
        p.update(items: items)
        p.move(7, rows: 10)
        #expect(p.selected == 7)
        p.update(items: Array(items.prefix(3)), keepSelection: true)
        #expect(p.selected == 2)
        p.update(items: items)
        #expect(p.selected == 0)
    }

    @Test func pasteIsOneCleanLine() {
        var p = PathPicker(text: "/tmp/")
        #expect(p.paste("a\nb\u{1B}[2J") == .edited)
        #expect(p.text == "/tmp/a b[2J")
    }

    @Test func rowsMapToItems() {
        var p = PathPicker()
        p.update(items: items)
        // 8 rows: input, rule, 5 list rows, hint.
        #expect(p.item(atRow: 1, rows: 8) == nil)
        #expect(p.item(atRow: 2, rows: 8) == nil)
        #expect(p.item(atRow: 3, rows: 8) == 0)
        #expect(p.item(atRow: 7, rows: 8) == 4)
        #expect(p.item(atRow: 8, rows: 8) == nil)
        p.move(6, rows: 8)  // scrolls: top 2
        #expect(p.item(atRow: 3, rows: 8) == 2)
    }

    @Test func renderFillsEveryRowAndParksTheCursorAfterTheText() {
        var p = PathPicker(text: "/tmp/r")
        p.update(items: items)
        let out = p.render(columns: 40, rows: 8, palette: .light)
        let rows = Self.rows(out)
        for r in 1...8 { #expect(rows[r]?.count == 40, "row \(r): \(rows[r]?.debugDescription ?? "nil")") }
        #expect(rows[1]!.hasPrefix(" Open: /tmp/r"))
        #expect(rows[3]!.hasPrefix("   note0.md"))
        #expect(rows[3]!.hasSuffix("sub "))
        #expect(rows[8]!.contains("Tab"))
        // " Open: " is 7 cells, then 6 of text: the cursor goes in column 14.
        #expect(out.hasSuffix(Control.moveTo(row: 1, column: 14) + Control.cursorShow))
    }

    @Test func longTextIsCutFromTheLeft() {
        let p = PathPicker(text: "/very/long/path/that/does/not/fit/in/the/pane/note.md")
        let line = p.inputLine(columns: 30)
        #expect(line.text.hasPrefix("…"))
        #expect(line.text.hasSuffix("note.md"))
        #expect(line.cursorColumn <= 30)
    }

    @Test func emptyListAndMessage() {
        var p = PathPicker(text: "zzz")
        p.message = "Can't open /x"
        let rows = Self.rows(p.render(columns: 30, rows: 6, palette: .dark))
        #expect(rows[3]!.contains("No matches"))
        #expect(rows[6]!.contains("Can't open /x"))
    }

    @Test func namesCantInjectEscapes() {
        var p = PathPicker(text: "a\u{07}")
        p.update(items: [.init(name: "x\u{1B}]0;evil\u{07}.md", detail: "\u{1B}[2J", isFolder: false)])
        let out = p.render(columns: 40, rows: 6, palette: .light)
        #expect(!out.contains("\u{07}"))
        #expect(!out.contains("\u{1B}]"))
        #expect(!out.contains("\u{1B}[2J"))
    }

    @Test func tinyPanesDontOverflow() {
        var p = PathPicker(text: "/")
        p.update(items: items)
        for rows in 1...4 {
            for r in Self.rows(p.render(columns: 10, rows: rows, palette: .light)).keys { #expect(r <= rows) }
        }
    }
}

@Suite struct ListSelectionTests {
    @Test func movesClampsAndScrolls() {
        var s = ListSelection(count: 10)
        s.move(5, visible: 3)
        #expect(s.selected == 5)
        #expect(s.top == 3)
        s.move(100, visible: 3)
        #expect(s.selected == 9)
        #expect(s.top == 7)
        #expect(s.index(atListRow: 0, visible: 3) == 7)
        #expect(s.index(atListRow: 3, visible: 3) == nil)
        s.update(count: 2)
        #expect(s.selected == 1)
        var empty = ListSelection(count: 0)
        empty.move(1, visible: 3)
        #expect(empty.selected == 0)
        #expect(empty.index(atListRow: 0, visible: 3) == nil)
    }
}
