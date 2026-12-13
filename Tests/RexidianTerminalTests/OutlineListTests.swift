import Testing
@testable import RexidianTerminal

@Suite struct OutlineListTests {
    private let items = (1...10).map { OutlineList.Item(level: $0 % 3 + 1, text: "Heading \($0)") }

    @Test func linesHaveTitleIndentedItemsAndHint() {
        let list = OutlineList(title: "a.md", items: [
            .init(level: 2, text: "Intro"), .init(level: 3, text: "Detail"), .init(level: 2, text: "End"),
        ])
        let lines = list.lines(columns: 50, rows: 6)
        #expect(lines.count == 6)
        #expect(lines.allSatisfy { $0.count == 50 })
        #expect(lines[0].hasPrefix(" Outline · a.md"))
        // Indent is relative to the shallowest heading.
        #expect(lines[1].hasPrefix("   Intro"))
        #expect(lines[2].hasPrefix("     Detail"))
        #expect(lines[3].hasPrefix("   End"))
        #expect(lines[4].trimmingCharacters(in: .whitespaces).isEmpty)
        #expect(lines[5].contains("Esc"))
    }

    @Test func longTextIsCutWithAnEllipsis() {
        #expect(TextRow.fit("abcdefgh", 5) == "abcd…")
        #expect(TextRow.fit("ab", 5) == "ab   ")
        #expect(TextRow.fit("a\u{1B}[2Jb", 5) == "a[2Jb")  // no escape sequences from heading text
    }

    @Test func movingScrollsToKeepTheSelectionVisible() {
        var list = OutlineList(title: "n", items: items)
        // 6 rows: 4 list rows.
        list.move(5, rows: 6)
        #expect(list.selected == 5)
        #expect(list.top == 2)
        list.move(-4, rows: 6)
        #expect(list.selected == 1)
        #expect(list.top == 1)
        list.move(100, rows: 6)
        #expect(list.selected == 9)
        #expect(list.top == 6)
        list.move(-100, rows: 6)
        #expect(list.selected == 0)
        #expect(list.top == 0)
    }

    @Test func tapRowsMapToItems() {
        var list = OutlineList(title: "n", items: items)
        list.select(7, rows: 6)  // top becomes 4
        #expect(list.item(atRow: 1, rows: 6) == nil)  // title
        #expect(list.item(atRow: 2, rows: 6) == 4)
        #expect(list.item(atRow: 5, rows: 6) == 7)
        #expect(list.item(atRow: 6, rows: 6) == nil)  // hint
    }

    @Test func tapBelowTheLastItemIsNothing() {
        let list = OutlineList(title: "n", items: Array(items.prefix(2)))
        #expect(list.item(atRow: 3, rows: 10) == 1)
        #expect(list.item(atRow: 4, rows: 10) == nil)
    }

    @Test func emptyOutlineSaysSo() {
        let list = OutlineList(title: "n", items: [])
        #expect(list.lines(columns: 40, rows: 5)[1].contains("No headings"))
        #expect(list.item(atRow: 2, rows: 5) == nil)
    }

    @Test func updateKeepsTheSelectionInRange() {
        var list = OutlineList(title: "n", items: items, selected: 9)
        list.update(items: Array(items.prefix(3)))
        #expect(list.selected == 2)
    }

    @Test func renderLeavesTheCursorOnTheSelectedRow() {
        // The iPad keeps the cursor's row above a docked keyboard.
        var list = OutlineList(title: "n", items: items)
        list.select(7, rows: 6)  // top 4, so row 2 + 3
        #expect(list.selectedRow(rows: 6) == 5)
        #expect(list.render(columns: 20, rows: 6, palette: .dark).hasSuffix("\u{1B}[5;1H"))
        #expect(OutlineList(title: "n", items: []).selectedRow(rows: 6) == 2)
    }

    @Test func renderPaintsEveryRowWithoutClearingTheScreen() {
        let list = OutlineList(title: "n", items: Array(items.prefix(2)), selected: 1)
        let out = list.render(columns: 20, rows: 4, palette: .light)
        #expect(!out.contains("\u{1B}[2J"))
        for row in 1...4 { #expect(out.contains("\u{1B}[\(row);1H")) }
        // Selected row (row 3) uses the selection background.
        #expect(out.contains("48;2;232;222;253m     Heading 2"))
        #expect(out.contains("48;2;255;255;255m   Heading 1"))
    }
}
