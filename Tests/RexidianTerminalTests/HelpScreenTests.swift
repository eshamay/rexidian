import Foundation
import Testing
@testable import RexidianTerminal

@Suite struct HelpScreenTests {
    let screen = HelpScreen(title: "Keys · Rexidian 9.9.9")

    @Test func everyRowIsExactlyThePaneWidth() {
        for columns in [5, 12, 30, 39, 40, 60, 120] {
            let rows = PathPickerTests.rows(screen.render(columns: columns, rows: 20, palette: .light))
            for r in 1...20 {
                #expect(rows[r]?.count == columns, "\(columns) cols, row \(r): \(rows[r]?.debugDescription ?? "nil")")
            }
        }
    }

    @Test func titleHintAndCursor() {
        let out = screen.render(columns: 60, rows: 10, palette: .dark)
        let rows = PathPickerTests.rows(out)
        #expect(rows[1]!.hasPrefix(" Keys · Rexidian 9.9.9"))
        #expect(rows[2]!.hasPrefix(" Reading"))
        #expect(rows[10]!.contains("Esc"))
        #expect(out.hasSuffix(Control.moveTo(row: 1)))
    }

    @Test func wrappingKeepsEveryWord() {
        let text = "Edit the text. A path (/, ~/, ./) lists that folder; other text searches the notes below it"
        for width in [1, 5, 12, 30, 200] {
            let lines = HelpScreen.wrap(text, width: width)
            #expect(lines.allSatisfy { $0.count <= max(1, width) })
            if width >= 12 { #expect(lines.joined(separator: " ") == text) }
            #expect(lines.joined().replacingOccurrences(of: " ", with: "") == text.replacingOccurrences(of: " ", with: ""))
        }
        #expect(HelpScreen.wrap("", width: 10) == [""])
    }

    @Test func wideAndNarrowLayouts() {
        #expect(screen.keyWidth(columns: 39) == 0)
        #expect(screen.keyWidth(columns: 100) == 40)
        let wide = screen.lines(columns: 100)
        #expect(wide.contains(.row(keys: "?", action: "Show this list")))
        let narrow = screen.lines(columns: 30)
        #expect(narrow.contains(.stackedKeys("?")))
        #expect(narrow.contains(.stackedAction("Show this list")))
        #expect(!narrow.contains { if case .row = $0 { return true } else { return false } })
    }

    @Test func everySectionAppears() {
        let all = screen.lines(columns: 80)
        for section in KeyHelp.sections { #expect(all.contains(.section(section.title))) }
    }

    @Test func scrollingClampsAndJumps() {
        var s = screen
        #expect(s.handle(.character("k"), rows: 10, columns: 80) == .none)
        #expect(s.handle(.character("j"), rows: 10, columns: 80) == .scrolled)
        #expect(s.top == 1)
        #expect(s.handle(.character("G"), rows: 10, columns: 80) == .scrolled)
        let bottom = s.top
        #expect(bottom == s.maxTop(rows: 10, columns: 80))
        #expect(s.handle(.down, rows: 10, columns: 80) == .none)
        #expect(s.handle(.character("g"), rows: 10, columns: 80) == .scrolled)
        #expect(s.top == 0)
        s.scroll(1000, rows: 10, columns: 80)
        #expect(s.top == bottom)
        // A wider pane needs fewer lines; clamping pulls the scroll back in range.
        s.clamp(rows: 40, columns: 120)
        #expect(s.top == s.maxTop(rows: 40, columns: 120))
    }

    @Test func closeKeys() {
        var s = screen
        for key in [Key.character("?"), .character("q"), .escape] {
            #expect(s.handle(key, rows: 10, columns: 80) == .close)
        }
        #expect(s.handle(.character("x"), rows: 10, columns: 80) == .none)
    }

    @Test func tinyPanesDontOverflow() {
        for rows in 1...3 {
            for r in PathPickerTests.rows(screen.render(columns: 20, rows: rows, palette: .light)).keys {
                #expect(r <= rows)
            }
        }
    }
}

@Suite struct KeyHelpTests {
    @Test func entriesAreFilledIn() {
        #expect(!KeyHelp.sections.isEmpty)
        for section in KeyHelp.sections {
            #expect(!section.entries.isEmpty, "\(section.title)")
            for entry in section.entries {
                #expect(!entry.keys.isEmpty && !entry.action.isEmpty, "\(section.title): \(entry)")
            }
        }
    }

    /// The keys Viewer.handle binds in the reading view. Keep this list next
    /// to that switch: a key added there and missing from KeyHelp fails here.
    @Test func everyReadingKeyIsListed() {
        let reading = ["j", "Down", "Enter", "Ctrl-E", "Ctrl-N", "k", "Up", "Ctrl-Y", "Ctrl-P",
                       "Space", "Page Down", "Ctrl-F", "b", "Page Up", "Ctrl-B", "d", "Ctrl-D", "u", "Ctrl-U",
                       "g", "Home", "G", "End", "y", "Esc", "r", "t", "+", "=", "-", "0", "?",
                       "q", "Ctrl-C", "Ctrl-Q", "Left", "Backspace", "[", "Right", "]", "Ctrl-O", "o", "/", "n", "N"]
        // "d, Ctrl-D / u, Ctrl-U" and "+ or = / - / 0" list several keys each.
        var tokens: Set<String> = []
        for entry in KeyHelp.sections.prefix(2).flatMap(\.entries) {
            for part in entry.keys.components(separatedBy: ", ") {
                for alt in part.components(separatedBy: " / ") {
                    for key in alt.components(separatedBy: " or ") { tokens.insert(key.trimmingCharacters(in: .whitespaces)) }
                }
            }
        }
        for key in reading {
            #expect(tokens.contains(key), "\(key) isn't in KeyHelp's Reading or Notes section")
        }
    }
}
