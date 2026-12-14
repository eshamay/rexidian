import Testing
@testable import RexidianTerminal

@Suite struct NavHeaderTests {
    /// The header's visible text, without escape sequences.
    static func plain(_ s: String) -> String {
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            if s[i] == "\u{1B}" {
                // CSI: ESC [ params final
                i = s.index(i, offsetBy: 2, limitedBy: s.endIndex) ?? s.endIndex
                while i < s.endIndex, !("@"..."~").contains(s[i]) { i = s.index(after: i) }
                if i < s.endIndex { i = s.index(after: i) }
            } else {
                out.append(s[i])
                i = s.index(after: i)
            }
        }
        return out
    }

    @Test func hitTargets() {
        #expect(NavHeader.hit(column: 0, columns: 80) == nil)
        for c in 1...3 { #expect(NavHeader.hit(column: c, columns: 80) == .back) }
        for c in 4...6 { #expect(NavHeader.hit(column: c, columns: 80) == .forward) }
        #expect(NavHeader.hit(column: 7, columns: 80) == nil)
        #expect(NavHeader.hit(column: 77, columns: 80) == nil)
        for c in 78...80 { #expect(NavHeader.hit(column: c, columns: 80) == .help) }
        #expect(NavHeader.hit(column: 81, columns: 80) == nil)
    }

    @Test func helpButtonOnTheRightUnlessNarrow() {
        let header = NavHeader(canGoBack: false, canGoForward: false, title: "Note")
        #expect(Self.plain(header.render(columns: 40, palette: .light)).hasSuffix(" ? "))
        #expect(Self.plain(header.render(columns: 16, palette: .light)).hasSuffix(" ? "))
        #expect(!Self.plain(header.render(columns: 15, palette: .light)).contains("?"))
        #expect(NavHeader.hit(column: 15, columns: 15) == nil)
        #expect(NavHeader.hit(column: 16, columns: 16) == .help)
    }

    @Test func rendersExactlyThePaneWidth() {
        let header = NavHeader(canGoBack: true, canGoForward: false, title: "Some Note.md")
        for columns in [1, 2, 5, 6, 7, 15, 16, 40, 81] {
            let text = Self.plain(header.render(columns: columns, palette: .light))
            #expect(text.count == columns, "columns \(columns): \(text.debugDescription)")
        }
        #expect(header.render(columns: 0, palette: .light) == "")
    }

    @Test func titleIsCentered() {
        let header = NavHeader(canGoBack: false, canGoForward: false, title: "Note")
        let text = Self.plain(header.render(columns: 40, palette: .light))
        #expect(text.hasPrefix(" ←  → "))
        let start = text.distance(from: text.startIndex, to: text.range(of: "Note")!.lowerBound)
        // 40 columns, 4-character title: centered in the middle of the pane.
        #expect(start == 18)
    }

    @Test func longTitleIsCut() {
        let header = NavHeader(canGoBack: false, canGoForward: false, title: String(repeating: "x", count: 50))
        let text = Self.plain(header.render(columns: 30, palette: .light))
        #expect(text.contains("…"))
        #expect(text.count == 30)
    }

    @Test func narrowPaneDropsTheTitle() {
        let header = NavHeader(canGoBack: true, canGoForward: true, title: "Note")
        let text = Self.plain(header.render(columns: 12, palette: .light))
        #expect(text == " ←  →       ")
    }

    @Test func titleCantInjectEscapes() {
        let header = NavHeader(canGoBack: false, canGoForward: false, title: "a\u{1B}]0;x\u{07}b")
        let rendered = header.render(columns: 40, palette: .light)
        #expect(!rendered.contains("\u{07}"))
        #expect(!rendered.contains("\u{1B}]"))
    }

    @Test func disabledArrowsAreFaint() {
        let p = ObsidianPalette.light
        let on = TextRow.sgr(fg: p.muted, bg: p.background)
        let off = TextRow.sgr(fg: p.disabled, bg: p.background)
        let backOnly = NavHeader(canGoBack: true, canGoForward: false, title: "").render(columns: 20, palette: p)
        #expect(backOnly.contains(on + " ← "))
        #expect(backOnly.contains(off + " → "))
        let forwardOnly = NavHeader(canGoBack: false, canGoForward: true, title: "").render(columns: 20, palette: p)
        #expect(forwardOnly.contains(off + " ← "))
        #expect(forwardOnly.contains(on + " → "))
    }

    @Test func drawsOnRowOne() {
        let header = NavHeader(canGoBack: false, canGoForward: false, title: "")
        #expect(header.render(columns: 10, palette: .dark).hasPrefix(Control.moveTo(row: 1)))
    }
}
