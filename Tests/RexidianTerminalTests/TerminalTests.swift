import Testing
@testable import RexidianTerminal

@Suite struct TerminalTests {
    @Test func darkBackgroundFromRexDefault() {
        // Reply captured from a Rex 1.0.1 tab with the default theme.
        #expect(BackgroundColor.isDark(osc11Reply: "\u{1B}]11;rgb:1717/1b1b/1818\u{1B}\\") == true)
    }

    @Test func lightBackground() {
        #expect(BackgroundColor.isDark(osc11Reply: "\u{1B}]11;rgb:f6f6/f7f7/f9f9\u{07}") == false)
    }

    @Test func malformedReply() {
        #expect(BackgroundColor.isDark(osc11Reply: "garbage") == nil)
    }

    @Test func titleStripsControlCharacters() {
        #expect(TerminalReport.title("a\u{1B}]52;evil\u{07}.md") == "\u{1B}]2;a]52;evil.md\u{1B}\\")
    }

    @Test func cellPixelSize() {
        let size = TerminalSize(columns: 80, rows: 24, pixelWidth: 640, pixelHeight: 384)
        #expect(size.cellPixelSize?.width == 8)
        #expect(size.cellPixelSize?.height == 16)
    }
}
