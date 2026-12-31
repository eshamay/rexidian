# How Rexidian works

## Why a program in a terminal pane

Rex for Mac draws only the block types compiled into the app; a third-party block type shows "Unsupported block". So Rexidian is a program that runs in an ordinary terminal pane and draws the note as images, with the kitty graphics protocol. The Rex Lua action in `rex/rexidian.lua` opens it in a split, so in practice it behaves like a block of its own.

```
Rex pane (any client)                        rexidian (runs on the Rex server's Mac)
┌──────────────────────┐  keys, pixel mouse  ┌─────────────────────────────────────────┐
│ kitty image tiles,   │  events, paste ───▶ │ Swift host                               │
│ cropped to the view  │ ◀── kitty images,   │   terminal I/O: raw mode, input, OSC     │
└──────────────────────┘     OSC 52/7501/2   │   kitty: transmit, place, crop, delete   │
                                             │   render host: offscreen WKWebView       │
                                             │        ▲ window.rexidian bridge (JS)      │
                                             │   web core (TypeScript, one HTML file)   │
                                             │     markdown-it + Obsidian syntax plugins│
                                             │     obsidian.css (default theme)         │
                                             └─────────────────────────────────────────┘
```

- **Web core (`web/`):** renders Obsidian Flavored Markdown to HTML and styles it like Obsidian's default Reading view. It's bundled into one self-contained `index.html` (JavaScript, CSS, and KaTeX fonts inlined), plus `mermaid.js`, which loads only when a note has a diagram. The page doesn't know about Rex. The host talks to it only through `window.rexidian` (`web/src/index.ts`): `render`, `click`, `anchor`, `select`/`selectWord`/`selectBlock`/`extendSelection`, `headings`, and `search`/`searchStep`. The page posts `layout` and `settled` messages as images, fonts, math, and diagrams finish loading.
- **Render host (`Sources/RexidianRender`):** loads the page in a WKWebView that's never put in a window, sizes its viewport to the pane, and takes snapshots of bands of the page. `TileLayout` cuts the page into tiles of whole terminal rows and works out which crops of which tiles fill the pane at a scroll position. `LinkResolver` turns link targets into notes, headings, files, or web URLs, the way Obsidian resolves them. `PathCompleter` lists folders and notes for the picker as the user types, and builds the search index off the main thread.
- **Kitty (`Sources/RexidianKitty`):** builds the graphics commands, parses replies, and sends pixels through POSIX shared memory (raw RGBA), with PNG files as a fallback. `RexidianCShim` provides `shm_open` and a fast zlib PNG encoder.
- **Terminal (`Sources/RexidianTerminal`):** raw mode, pane size in cells and pixels, input decoding (keys, SGR mouse with pixel positions, bracketed paste, kitty and OSC replies), click, drag, and tap gestures, the text rows for the outline, search bar, and picker (`PathPicker`), and the tab title, status (OSC 7501), and clipboard (OSC 52) reports.
- **Viewer (`Sources/rexidian/Viewer.swift`):** the event loop. Input and file changes set flags; one work loop renders, re-tiles, applies clicks and selections, searches, and draws, one step at a time, because a snapshot scrolls the page and nothing else may touch the web view meanwhile.

## Opening a note from another Mac

Rex for Mac loads the key binding on the Mac where you press the keys. When `ctx.server` names a remote host, the Lua action calls `client.action` on that host with the originating session ID, block ID and optional file argument. The host runs its own `rexidian_open` without a remote target. This keeps the viewer path, home folder expansion and file checks on the machine that owns the note.

The host reads the foreground process's working directory and anchors the split to the same block. A failed remote call returns the error to the client. Retrying locally could open a second pane if the first request already created one.

## Design rules

These come from measuring Rex 1.0.1 (the next section). Breaking one of them shows up as black or missing tiles, mostly on the iPad.

- **Never clear the screen with ED 2 (`ESC [2J`) while images are stored.** Rex deletes their data, and later placements fail with `ENOENT`. Text is erased line by line.
- **Scroll by placing new crops, not by sending new images.** Tiles stay stored; a scroll frame is a few hundred bytes. Frames are wrapped in synchronized output (mode 2026).
- **Keep tiles small and stored images under a budget.** Each tile is at most 16 MiB decoded and at most 4096 px tall. All stored images together stay under 100 MiB, because Rex keeps about 128 MiB per terminal and drops the oldest first, even if it's on screen.
- **Every layout gets fresh image ids.** Reusing ids across layouts let a late delete or reply hit a tile on screen.
- **Snapshot into a buffer of the exact pane size.** WKWebView doesn't always honor `snapshotWidth` (at a scale of 1.875 it returned a 2× image), so `RGBA.pixels(of:width:height:)` draws every snapshot at the size the crop math expects.
- **No `requestAnimationFrame` or CSS transitions in the page.** A web view with no window never runs animation frames. Page callbacks use `setTimeout`, and transitions are turned off.
- **Re-render on every resize.** A pane's size follows whichever client typed last, and the Mac and the iPad have different cell sizes.
- **Park the cursor where the user is looking.** Rex for iPad shifts its view to keep the cursor, even a hidden one, above a docked keyboard. The cursor stays on row 1 (the header) while reading, on the selected heading in the outline, and after the query in the search bar.

## Measured Rex behavior

Comments in the code refer to these measurements as S1–S8. All were taken with Rex server 1.0.1 on an Apple silicon MacBook Pro, Rex for Mac 1.0.0, and Rex for iPad 1.0.1 over Tailscale.

| Id | Question | Result |
|---|---|---|
| S1 | Does Rex for iPad draw kitty graphics sent by a program on the Mac? | Yes, both direct (`t=d`) and file-path (`t=f`) transfers. The terminal answers the kitty query with `OK`. |
| S2 | Can a command-line program render with a WKWebView that has no window? | Yes, with activation policy `.prohibited` and a running main loop; no prompts. Warm: page loaded in 175–240 ms, render 4–33 ms, full-page snapshot 7–68 ms. Cold start about 1.15 s. Height changes after render as images, fonts, and diagrams load. |
| S3 | Can a program scroll by re-placing crops of one stored image? | Yes, smoothly on both clients, once every key in a batched read is applied (Rex batches key repeat). ED 2 deletes stored images. Largest accepted image: 1600×8192 px OK, 1600×16384 px rejected. |
| S4 | Are reported pixel sizes points or device pixels? | Device pixels. iPad: 16×30 px cells. Mac: 11×21 px on a 1× display, 42 px rows on Retina. A pane nobody is viewing reports 80×24 cells at 8×16 px. |
| S5 | How fast is keystroke → snapshot → Rex's `OK`? | Changed rows only: 2–4 ms. Whole viewport: 12–52 ms, most of it PNG encoding or Rex decoding. Shared memory (`t=s`, raw RGBA) is the fastest path. Rex rejects raw RGBA by file path (`EBADF`); only PNG works that way. |
| S6 | How much image data does a terminal keep? | About 128 MiB; the oldest image is dropped first, even if it's on screen. Same with the iPad attached. |
| S7 | What does Rex for iPad send for taps and drags? | A tap is a press and release about 1 ms apart; a double tap is two taps about 120 ms apart. A finger drag arrives as wheel events, never as motion. Long press starts Rex's own text selection, and the program gets nothing. |
| S8 | Does Rex for iPad resize a pane for a docked keyboard? | No. Pane sizes don't change when the keyboard docks or hides. The iPad shifts its own view to keep the text cursor visible instead. |

## Styling

`web/src/styles/obsidian.css` reproduces Obsidian 1.12.7's default theme (Reading view, light and dark): font stack, sizes, spacing, colors, callouts, tables, code, and Properties. The values were measured from Obsidian's own stylesheet and checked against its documentation. The rules themselves are written for Rexidian's markup.

UI drawn outside the page uses the same values:

- **Text rows (outline, search bar, picker):** `--background-primary` (`#ffffff` / `#1e1e1e`), `--text-normal` (`#222222` / `#dadada`), `--text-muted` (`#5c5c5c` / `#b3b3b3`). The selected row is `--text-selection` (accent `hsl(258, 88%, 66%)` at 0.2 in light, 0.33 in dark) composited on the background. In `Sources/RexidianTerminal/ObsidianPalette.swift`.
- **Selection:** boxes over each selected line of text in `--text-selection`, blended with multiply in light and screen in dark, so text keeps its color. WebKit's own selection painting fills the gaps between lines out to the page edges, which Obsidian doesn't do.
- **Search matches** (Obsidian 1.15.1, `.search-highlight > div`): a 2 px ring in `--text-normal` at 30% opacity, blended with darken in light and lighten in dark, on each match. The current match gets a 3 px ring in `--text-accent` (`--color-accent` in light, `--color-accent-1` in dark), fully opaque. No fill.
