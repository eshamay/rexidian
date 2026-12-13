import Testing
@testable import RexidianTerminal

@Suite struct SearchBarTests {
    @Test func typingEditsTheQuery() {
        var bar = SearchBar()
        #expect(bar.handle(.character("a")) == .edited)
        #expect(bar.handle(.character("b")) == .edited)
        #expect(bar.query == "ab")
        #expect(bar.handle(.backspace) == .edited)
        #expect(bar.query == "a")
        #expect(bar.handle(.enter) == .submit)
    }

    @Test func escapeOrBackspaceOnEmptyCancels() {
        var bar = SearchBar(query: "x")
        #expect(bar.handle(.escape) == .cancel)
        bar = SearchBar()
        #expect(bar.handle(.backspace) == .cancel)
    }

    @Test func controlKeysClearAndDeleteWords() {
        var bar = SearchBar(query: "red green ")
        #expect(bar.handle(.control("w")) == .edited)
        #expect(bar.query == "red ")
        #expect(bar.handle(.control("u")) == .edited)
        #expect(bar.query == "")
        #expect(bar.handle(.control("u")) == .none)
        #expect(bar.handle(.down) == .none)
    }

    @Test func pasteIsOneCleanLine() {
        var bar = SearchBar(query: "a")
        #expect(bar.paste("b\nc\u{1B}[2J") == .edited)
        #expect(bar.query == "ab c[2J")
    }

    @Test func statusText() {
        #expect(SearchBar.status(count: 12, active: 2, query: "x") == "3 of 12")
        #expect(SearchBar.status(count: 0, active: -1, query: "x") == "No matches")
        #expect(SearchBar.status(count: 0, active: -1, query: "") == "")
        #expect(SearchBar.status(count: 1000, active: 0, query: "e") == "1 of 1000+")
    }

    @Test func renderDrawsOneRowAndShowsTheCursorAfterTheQuery() {
        let bar = SearchBar(query: "cat")
        let out = bar.render(columns: 30, row: 24, palette: .light, count: 3, active: 0)
        #expect(out.hasPrefix("\u{1B}[24;1H"))
        #expect(out.contains("/cat"))
        #expect(out.contains("1 of 3 "))
        #expect(out.hasSuffix("\u{1B}[24;5H\u{1B}[?25h"))
        #expect(!out.contains("\u{1B}[2J"))
    }

    @Test func longQueryKeepsItsEndInView() {
        let bar = SearchBar(query: String(repeating: "a", count: 50) + "END")
        let out = bar.render(columns: 20, row: 1, palette: .dark, count: 0, active: -1)
        #expect(out.contains("END"))
        #expect(out.contains("No matches"))
    }
}
