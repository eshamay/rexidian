# Changelog

## 0.1.0 (2026-12-13)

First release: a read-only Markdown viewer for Rex panes, styled like Obsidian's Reading view.

- **Rendering:** Obsidian Flavored Markdown with Obsidian's default theme, light and dark: Properties, callouts (with folding), wikilinks, tags, block ids, `==highlights==`, `%%comments%%`, footnotes, task lists, tables, syntax-highlighted code, KaTeX math, Mermaid diagrams, and images.
- **Viewing:** smooth scrolling by key, wheel, trackpad, or finger; light and dark themes, picked from the terminal background; text zoom; and live reload when the file changes.
- **Links:** wikilinks and relative links open in the same pane, with back and forward. Heading links scroll. Web links open through `rex open`.
- **Selection and copy:** drag to select on the Mac. Double click or tap for a word, triple for a paragraph, then click or tap to extend. Selections are copied to the device you're using through OSC 52, and `y` copies again.
- **Outline:** `o` lists the headings; jump with Enter or a tap.
- **Search:** `/` highlights matches as you type, as Obsidian draws them. `n` and `N` step through them.
- **iPad:** tested with Rex for iPad over Tailscale. Taps select text, and a docked keyboard doesn't hide the end of a note.
- **Rex integration:** a Lua action with an `alt+cmd+m` file picker that opens notes in a split, and an `mdv` shell helper.
