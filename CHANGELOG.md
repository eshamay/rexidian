# Changelog

Release notes for each version of Rexidian. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and version numbers follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html). Before 1.0, a minor version (0.x) may change keys, options, or behavior.

Each version lists its changes under these headings, leaving out any that are empty:

- **Added:** new features.
- **Changed:** changes to existing behavior, keys, or options.
- **Deprecated:** features that will be removed in a later version.
- **Removed:** features taken out.
- **Fixed:** bug fixes.
- **Security:** fixes for vulnerabilities.

Changes that aren't released yet go under **Unreleased** at the top. When a version is released, that section is renamed to the version number and date, and a new empty Unreleased section is started.

## [Unreleased]

### Fixed

- Option-Command-M uses the session host's Rexidian installation and notes when you connect from another Mac. Update `rex/rexidian.lua` on the client Mac and reload its Rex configuration.

## [0.4.0] - 2026-12-14

### Added

- `?` shows every key and gesture, grouped by reading, notes, outline, search, picker, and mouse and touch. The `?` at the right end of the top row opens it too, so it works on the iPad without a keyboard. Scroll with the usual keys or the wheel, and close it with `?`, Esc, `q`, or a tap.

## [0.3.0] - 2026-12-13

### Added

- A picker drawn in the pane that updates on every key: type a path and it lists that folder (`/tm` shows `tmp/`, `/tmp/notes/` shows its folders and notes), or type part of a note's name to search the notes below the folder. Tab completes, Enter opens, and a click or tap opens an entry. It lists only folders and Markdown files.
- Ctrl-O opens the picker while reading. The note you pick replaces the current one, and Left goes back to it.
- `rexidian` with no file, or with a folder, starts with the picker.

### Changed

- Option-Command-M (`alt+cmd+m`) opens the split straight into Rexidian's picker instead of Rex's command palette. `rex do rexidian_open file=…` still opens a file directly.

## [0.2.0] - 2026-12-13

### Added

- The Open Markdown picker (`alt+cmd+m`) accepts a typed path: any file, such as `/tmp/a.md`, `~/notes/b.md`, or `../c.md` (relative to the folder being listed), or a folder, which lists the Markdown files below it. `rex do rexidian_open file=…` accepts `~` and relative paths too.
- A note can be opened without its `.md` extension, as in Obsidian: `rexidian notes/todo` opens `notes/todo.md`, and the picker accepts it too.
- A header on the top row of the pane, like Obsidian's: back and forward arrows and the note's name. Click or tap an arrow to go back or forward between the notes you've opened from links.
- Left and Right go back and forward between notes, as Backspace / `[` and `]` already did.

### Fixed

- The picker opens even when the folder has no Markdown files, so you can type a path.

## [0.1.1] - 2026-12-13

### Fixed

- A "Render failed" message no longer flashes when a note opens in a new pane. Rexidian now waits for its page to load before rendering, even when the pane is resized or the file changes during startup.

## [0.1.0] - 2026-12-13

First release: a read-only Markdown viewer for Rex panes, styled like Obsidian's Reading view. Tested with Rex 1.0.1 on a MacBook and on an iPad (see [docs/compatibility.md](docs/compatibility.md)).

### Added

- **Rendering:** Obsidian Flavored Markdown with Obsidian's default theme, light and dark: Properties, callouts (with folding), wikilinks, tags, block ids, `==highlights==`, `%%comments%%`, footnotes, task lists, tables, syntax-highlighted code, KaTeX math, Mermaid diagrams, and images.
- **Viewing:** smooth scrolling by key, wheel, trackpad, or finger; light and dark themes, picked from the terminal background; text zoom; and live reload when the file changes.
- **Links:** wikilinks and relative links open in the same pane, with back and forward. Heading links scroll. Web links open through `rex open`.
- **Selection and copy:** drag to select on the Mac. Double click or tap for a word, triple for a paragraph, then click or tap to extend. Selections are copied to the device you're using through OSC 52, and `y` copies again.
- **Outline:** `o` lists the headings; jump with Enter or a tap.
- **Search:** `/` highlights matches as you type, as Obsidian draws them. `n` and `N` step through them.
- **iPad:** taps select text, and a docked keyboard doesn't hide the end of a note.
- **Rex integration:** a Lua action with an `alt+cmd+m` file picker that opens notes in a split, and an `mdv` shell helper.
- **Export:** `--export-png` renders a whole note to a PNG without a terminal.

[Unreleased]: https://github.com/eshamay/rexidian/compare/v0.4.0...HEAD
[0.4.0]: https://github.com/eshamay/rexidian/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/eshamay/rexidian/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/eshamay/rexidian/compare/v0.1.1...v0.2.0
[0.1.1]: https://github.com/eshamay/rexidian/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/eshamay/rexidian/releases/tag/v0.1.0
