# Roadmap

Version 0.1.0 is a read-only viewer. This is what's planned next, roughly in order. Nothing here has a date.

## Editing

Obsidian-style live preview, where Markdown syntax shows only on the line you're editing:

- An editor built on CodeMirror 6 and `@lezer/markdown`, the engine Obsidian's editor uses, styled with Obsidian's editor theme. A source-mode toggle.
- A key to switch between reading and editing, keeping your place.
- Full key handling through the kitty keyboard protocol, so modifier keys (Shift and Option with arrows, word and line movement, undo and redo) reach the editor. Paste into the editor.
- Saving like Obsidian: automatic, with atomic writes, and a prompt when the file changed on disk while you were editing.
- Fast redraws: only the changed rows of the pane are sent after each keystroke. Measured at 2–4 ms in testing.
- The iPad's on-screen keyboard, autocorrect, and tap-to-place-cursor.

## Vault features

- Vault awareness: find the vault root (`.obsidian/`), and dim links to notes that don't exist, as Obsidian does.
- A quick switcher for notes, using Rex's own picker.
- Backlinks: which notes link to this one.
- Embedded notes and note sections (`![[Note]]`, `![[Note#Heading]]`) shown inline.
- Tag search, and editing properties.

## Themes and appearance

- Follow Rex's theme colors as an optional skin.
- Load CSS snippets, as Obsidian does from `.obsidian/snippets/`.
- Support for Obsidian community themes, where they work with the reading view's markup.
- More reading-view settings from Obsidian: readable line length off, heading folding, and the inline title by default.

## Viewer improvements

- Search: match case and whole-word options, and regular expressions.
- Outline: filter by typing, and show the outline beside the note on wide panes.
- Open web links on the device you're using without needing Rex's Remote Control setting.
- A tap gesture to open the outline and search on the iPad without a keyboard.
- A native Rex block, if Rex adds support for third-party block renderers. The web core is already independent of Rex, so it could move into such a block unchanged.
