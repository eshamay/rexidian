import Foundation

/// Every key and gesture, for the `?` help screen. The wording follows the
/// tables in docs/usage.md; change both when a key changes.
public enum KeyHelp {
    public struct Entry: Equatable, Sendable {
        public let keys: String
        public let action: String
        public init(_ keys: String, _ action: String) {
            self.keys = keys
            self.action = action
        }
    }

    public struct Section: Equatable, Sendable {
        public let title: String
        public let entries: [Entry]
        public init(_ title: String, _ entries: [Entry]) {
            self.title = title
            self.entries = entries
        }
    }

    public static let sections: [Section] = [
        Section("Reading", [
            Entry("j, Down, Enter, Ctrl-E, Ctrl-N", "Scroll down a line"),
            Entry("k, Up, Ctrl-Y, Ctrl-P", "Scroll up a line"),
            Entry("Space, Page Down, Ctrl-F", "Page down"),
            Entry("b, Page Up, Ctrl-B", "Page up"),
            Entry("d, Ctrl-D / u, Ctrl-U", "Half a page down / up"),
            Entry("g, Home / G, End", "Top / bottom of the note"),
            Entry("y", "Copy the selected text"),
            Entry("Esc", "Clear the selection and the search highlights"),
            Entry("r", "Reload the file"),
            Entry("t", "Switch between the light and dark themes"),
            Entry("+ or = / - / 0", "Larger text / smaller text / default size"),
            Entry("?", "Show this list"),
            Entry("q, Ctrl-C, Ctrl-Q", "Quit"),
        ]),
        Section("Notes", [
            Entry("Left, Backspace, [", "Back to the previous note"),
            Entry("Right, ]", "Forward again"),
            Entry("Ctrl-O", "Open another note with the picker"),
            Entry("o", "Outline: jump to a heading"),
            Entry("/", "Search in the note"),
            Entry("n / N", "Next / previous search match"),
        ]),
        Section("Outline (o)", [
            Entry("j, Down, Tab, Ctrl-N / k, Up, Ctrl-P", "Move the selection"),
            Entry("Space, Page Down, Ctrl-F, Ctrl-D / b, Page Up, Ctrl-B, Ctrl-U", "Move by a page"),
            Entry("g, Home / G, End", "First / last heading"),
            Entry("Enter, l, or click a heading", "Jump to that heading"),
            Entry("?", "Show this list"),
            Entry("Esc, o, q, or click off the list", "Close the outline"),
        ]),
        Section("Search (/)", [
            Entry("Typing, paste", "Edit the search"),
            Entry("Backspace", "Delete a character; on an empty search, close it"),
            Entry("Ctrl-U / Ctrl-W", "Clear the search / delete the last word"),
            Entry("Enter", "Close the box and keep the highlights; then n / N step through them"),
            Entry("Esc", "Close the box and clear the highlights"),
        ]),
        Section("Picker (Ctrl-O)", [
            Entry("Typing, paste, Backspace", "Edit the text. A path (/, ~/, ./) lists that folder; other text searches the notes below it"),
            Entry("Ctrl-U / Ctrl-W", "Clear the text / delete the last part of the path"),
            Entry("Up, Down, Ctrl-P, Ctrl-N, Page Up, Page Down", "Move the selection"),
            Entry("Tab", "Complete the selected entry"),
            Entry("Enter, or click an entry", "Open the note, or go into the folder"),
            Entry("Esc", "Close the picker; quit if no note is open yet"),
        ]),
        Section("Mouse and touch", [
            Entry("Wheel, trackpad, one-finger drag", "Scroll"),
            Entry("Click or tap a link", "Follow it"),
            Entry("Click or tap ← / → at the top left", "Back / forward between notes"),
            Entry("Click or tap ? at the top right", "Show this list"),
            Entry("Click or tap a callout title", "Fold or unfold it"),
            Entry("Drag (Mac)", "Select text; copied when you let go"),
            Entry("Double / triple click or tap", "Select a word / a paragraph"),
            Entry("Click or tap after a word selection", "Extend it to there"),
        ]),
    ]
}
