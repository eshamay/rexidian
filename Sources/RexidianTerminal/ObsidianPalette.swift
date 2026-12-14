import Foundation

/// Colors (0–255 RGB) for the UI the viewer draws in terminal cells: the
/// outline, the search bar, and the header.
public struct ObsidianPalette: Equatable, Sendable {
    public var background: (UInt8, UInt8, UInt8)
    public var text: (UInt8, UInt8, UInt8)
    public var muted: (UInt8, UInt8, UInt8)
    public var selected: (UInt8, UInt8, UInt8)
    /// A disabled icon button.
    public var disabled: (UInt8, UInt8, UInt8)

    /// Obsidian's default theme (docs/architecture.md § Styling):
    /// `--background-primary`, `--text-normal`, `--text-muted`, and for the
    /// selected row `--text-selection` composited on the background
    /// (accent hsl(258, 88%, 66%) = #8a5cf5 at 0.2 in light, 0.33 in dark).
    /// A disabled button is `.clickable-icon[aria-disabled=true]`: `--text-muted`
    /// at opacity 0.4, composited on the background.
    public static let light = ObsidianPalette(background: (0xFF, 0xFF, 0xFF), text: (0x22, 0x22, 0x22),
                                              muted: (0x5C, 0x5C, 0x5C), selected: (232, 222, 253),
                                              disabled: (190, 190, 190))
    public static let dark = ObsidianPalette(background: (0x1E, 0x1E, 0x1E), text: (0xDA, 0xDA, 0xDA),
                                             muted: (0xB3, 0xB3, 0xB3), selected: (66, 50, 101),
                                             disabled: (90, 90, 90))

    public static func == (a: ObsidianPalette, b: ObsidianPalette) -> Bool {
        a.background == b.background && a.text == b.text && a.muted == b.muted && a.selected == b.selected
            && a.disabled == b.disabled
    }
}

/// Helpers for drawing one row of text.
enum TextRow {
    /// SGR for a true-color foreground and background.
    static func sgr(fg: (UInt8, UInt8, UInt8), bg: (UInt8, UInt8, UInt8)) -> String {
        "\u{1B}[38;2;\(fg.0);\(fg.1);\(fg.2);48;2;\(bg.0);\(bg.1);\(bg.2)m"
    }

    /// Removes control characters, so text from a note can't inject escape sequences.
    static func clean(_ text: String) -> String {
        String(text.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F }.map(Character.init))
    }

    /// Pads `text` with spaces to `width`, or cuts it and ends with "…". Control characters are dropped.
    /// Characters count as one cell each; wide characters may overflow.
    static func fit(_ text: String, _ width: Int) -> String {
        let clean = clean(text)
        guard width > 0 else { return "" }
        if clean.count <= width { return clean + String(repeating: " ", count: width - clean.count) }
        return String(clean.prefix(width - 1)) + "…"
    }
}
