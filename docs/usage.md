# Using Rexidian

## Opening a note

| How | What it does |
|---|---|
| **Option-Command-M** (`alt+cmd+m`) | Needs `rex/rexidian.lua` loaded from `~/.config/rex/init.lua` (see the README). Opens a split on the right that starts with the picker (see below) on the focused pane's working folder. |
| `rexidian note.md` | Shows the note in the current pane. Press `q` to return to the shell. `.md` may be left off. |
| `rexidian` or `rexidian FOLDER` | Starts with the picker on the current folder, or on `FOLDER`. |
| Ctrl-O | While reading a note: opens the picker on the note's folder. The note you pick replaces this one, and Left goes back. |
| `mdv note.md` | After `source /path/to/rexidian/rex/mdv.sh` in your shell's rc file: opens the note in a split to the right of the current pane. `mdv note.md --ratio 0.4` sets the split size. |
| `rex do rexidian_open file=/abs/path/note.md` | Runs the Lua action without the picker, for scripts and other key bindings. The path may start with `~` or be relative to the focused pane's working folder. |

The view reloads by itself when the file changes on disk.

The top row is a header, like Obsidian's: back and forward arrows on the left, the note's name in the middle, and `?` on the right, which shows every key. An arrow is dimmed when there's no note to go back or forward to.

### Opening from a second Mac

After [setting up the shortcut on both Macs](../README.md#using-a-second-mac), press Option-Command-M in the remote shell, type part of a note's name and press Enter. The shell stays on the left.

If `rex-run` reports a viewer path under the wrong user's home folder, run `rex keymap | grep rexidian_open` in a **local terminal on each Mac**. Update the Lua file shown on the client and run `rex config reload` there. A shell inside the remote session checks the host's configuration.

## Keys

### Reading

| Key | Action |
|---|---|
| `j`, Down, Enter, Ctrl-E, Ctrl-N | Scroll down a line |
| `k`, Up, Ctrl-Y, Ctrl-P | Scroll up a line |
| Space, Page Down, Ctrl-F | Page down |
| `b`, Page Up, Ctrl-B | Page up |
| `d`, Ctrl-D / `u`, Ctrl-U | Half a page down / up |
| `g`, Home / `G`, End | Top / bottom of the note |
| `o` | Open the outline (see below) |
| `/` | Search (see below) |
| Ctrl-O | Open another note with the picker (see below) |
| `n` / `N` | Next / previous search match |
| `y` | Copy the selected text |
| Esc | Clear the selection and the search highlights |
| Left, Backspace, or `[` | Back to the previous note |
| Right or `]` | Forward again |
| `r` | Reload the file |
| `t` | Switch between the light and dark themes |
| `+` or `=` / `-` / `0` | Larger text / smaller text / default size |
| `?` | Show every key and gesture (see below) |
| `q`, Ctrl-C, Ctrl-Q | Quit |

Repeated keys are applied together, so holding `j` scrolls smoothly.

### Outline

`o` replaces the note with a list of its headings, indented by level, with the section you were reading selected. Headings inside folded callouts are left out.

| Key | Action |
|---|---|
| `j`, Down, Tab, Ctrl-N / `k`, Up, Ctrl-P | Move the selection |
| Space, Page Down, Ctrl-F, Ctrl-D / `b`, Page Up, Ctrl-B, Ctrl-U | Move by a page |
| `g`, Home / `G`, End | First / last heading |
| Mouse wheel | Move the selection |
| Enter or `l`, or click or tap a heading | Jump to that heading |
| `?` | Show every key and gesture |
| Esc, `o`, `q`, or click anywhere off the list | Close the outline |

### Search

`/` opens a search box on the bottom row. Matches are highlighted as you type, ignoring case, and the box shows "3 of 12" or "No matches". The current match scrolls into view a third of the way down the pane.

| Key | Action |
|---|---|
| Typing, paste | Edit the search |
| Backspace | Delete a character; on an empty search, close it |
| Ctrl-U / Ctrl-W | Clear the search / delete the last word |
| Enter | Close the box and keep the highlights; then `n` / `N` step through them (wrapping around), and the tab status shows the position |
| Esc | Close the box and clear the highlights |

A match can run across bold, italic, or a link, but not from one paragraph into the next. Text inside folded callouts isn't matched.

### Key list

`?`, or a click or tap on `?` at the right end of the top row, replaces the pane with a list of every key and gesture, grouped as on this page. On a narrow pane each key goes on its own line with its action under it.

| Key | Action |
|---|---|
| `j` / `k`, Up / Down, Space / `b`, Page Down / Page Up, `d` / `u`, `g` / `G`, mouse wheel | Scroll the list |
| `?`, Esc, `q`, or click or tap anywhere | Close it and go back to the note or the outline |

### Picker

The picker lists folders and Markdown files and updates on every key you type. Other files don't appear, but you can type a path to any readable file and press Enter.

- **A path** (text that starts with `/`, `~/`, or `.`, or contains `/`) lists that folder: `/tm` shows `tmp/`, and `/tmp/notes/` shows what's in `/tmp/notes`. Names are matched from the start, ignoring case, and folders come first. Relative paths start at the picker's folder. Hidden files and folders appear once you type a `.`.
- **Other text** searches the notes up to four folders below the picker's folder (skipping hidden folders and `node_modules`). The letters you type must appear in order, and matches at the start of a word come first: `mtg` finds `notes/2026/Meeting Notes.md`.

| Key | Action |
|---|---|
| Typing, paste, Backspace | Edit the text |
| Ctrl-U / Ctrl-W | Clear the text / delete the last part of the path |
| Up, Down, Ctrl-P, Ctrl-N, Page Up, Page Down, mouse wheel | Move the selection |
| Tab | Complete the selected entry: a folder lists its contents, a note fills in its path |
| Enter, or click or tap an entry | Open the selected note, or go into the selected folder. With nothing listed, open the typed path (`.md` may be left off) |
| Esc | Close the picker and go back to the note. If no note is open yet, quit |

## Mouse and touch

| Gesture | Mac | iPad |
|---|---|---|
| Scroll | Wheel or trackpad | Drag with one finger |
| Follow a link | Click | Tap |
| Back or forward between notes | Click an arrow at the top left | Tap an arrow at the top left |
| Show every key | Click `?` at the top right | Tap `?` at the top right |
| Fold or unfold a callout | Click its title | Tap its title |
| Select text | Drag, then let go to copy | — (Rex for iPad doesn't pass finger drags to programs) |
| Select a word | Double click | Double tap |
| Select a paragraph | Triple click | Triple tap |
| Extend a word or paragraph selection | Click where it should end | Tap where it should end |
| Clear the selection | Click elsewhere (after a drag), or Esc | Esc, or `y` (copies, then clears) |

Every new selection is copied to the clipboard of the device you're using, through the terminal's clipboard support (OSC 52). The tab shows "Copied N characters". Dragging into the header, the first row of the note, or the bottom row scrolls, so a selection can be longer than the pane. A selection made by double or triple clicking grows with each later click until you press `y` or Esc.

## Links

- **Wikilinks** (`[[Note]]`, `[[Note|alias]]`, `[[Note#Heading]]`): looked up next to the current note, then from the vault root (the nearest folder above that contains `.obsidian`), then by file name anywhere in the vault. The note opens in the same pane; Left, Backspace, or the back arrow returns. Clicking a link to a note that doesn't exist says so in the tab status. (Obsidian also dims such links; Rexidian doesn't yet.)
- **Relative Markdown links** (`[text](other.md#heading)`) open the same way.
- **Heading links** (`#heading`) scroll within the note.
- **Web and mail links** (`http`, `https`, `mailto`) open with `rex open` on the device you're using. That needs **Remote Control** turned on in the Rex app (Settings > General). Without it, the link opens in the Mac's browser, and the tab status explains why.
- **Links to other files** open with their default app on the Mac, but only for documents and media: images, PDF, plain text, CSV, JSON, audio, and video. Other file types aren't opened from a link, because opening a script or an app would run it.

## Command-line options

| Option | Meaning |
|---|---|
| `--theme auto\|light\|dark` | Color theme. `auto` (the default) picks light or dark from the terminal's background color. |
| `--title` | Show the file name as a heading above the note, like Obsidian's inline title. |
| `--zoom N` | Text size multiplier (default 1.0). Body text is sized to the terminal's row height. |
| `--no-shared-memory` | Send images as PNG files instead of through shared memory. Use it if images don't appear. |
| `--log FILE` | Append diagnostics to `FILE`. |
| `--export-png FILE` | Render the whole note to a PNG and exit, without a terminal. |
| `--export-width N` | With `--export-png`: page width in CSS pixels (default 800). |
| `--export-scale N` | With `--export-png`: pixels per CSS pixel (default 2). |
| `--version`, `--help` | Version and help. |

## What renders

Rexidian follows Obsidian's default Reading view: the system font at 16 px with line height 1.5, a 700 px column, and the heading sizes and colors of the default theme. It supports:

- **Properties:** YAML frontmatter shown as Obsidian's Properties block, with tags, lists, dates, and checkboxes.
- **Callouts:** all of Obsidian's callout types, including custom titles, folding (`[!note]-` and `[!note]+`), and nesting.
- **Links and tags:** wikilinks and aliases, `#tags` and nested tags, block ids (`^id`).
- **Formatting:** bold, italic, strikethrough, `==highlight==`, inline code, footnotes and inline footnotes, task lists, tables, and blockquotes. `%%comments%%` are hidden.
- **Code:** fenced code with syntax highlighting.
- **Math and diagrams:** KaTeX math, inline and display, and Mermaid diagrams.
- **Images:** local and embedded images (`![[image.png]]`). A missing image shows as a dimmed link, as in Obsidian.
