# Rexidian

[![CI](https://github.com/eshamay/rexidian/actions/workflows/ci.yml/badge.svg)](https://github.com/eshamay/rexidian/actions/workflows/ci.yml)

Read Markdown notes in a [Rex](https://www.superlogical.com/rex) pane, styled and behaving like [Obsidian](https://obsidian.md)'s Reading view: callouts, wikilinks, properties, math, Mermaid diagrams, and code highlighting. You can also follow links between notes, select and copy text, jump through an outline, and search. It works from Rex on the Mac and on the iPad.

<p>
  <img src="docs/images/light.png" alt="A note in the light theme: properties, headings, formatting, and links" width="49%">
  <img src="docs/images/dark.png" alt="The same note in the dark theme: callouts and highlighted code" width="49%">
</p>

**Version 0.4** is a read-only viewer. Editing is on the [roadmap](ROADMAP.md).

## How it works

Rex draws only the block types built into the app, so Rexidian is a program that runs in an ordinary Rex terminal pane:

1. A TypeScript web core renders Obsidian Flavored Markdown to HTML, with CSS that reproduces Obsidian's default theme.
2. A Swift program loads that page in an offscreen WebKit view and takes snapshots of it.
3. The snapshots reach the pane as kitty graphics. Scrolling moves crops of stored images, so scrolling sends almost nothing.
4. Keys, mouse clicks, taps, and pastes come back from the terminal and go to the page.

The program runs on the Mac that runs the Rex server. Any Rex client attached to that server can view it, including Rex for iPad over the network. Details: [docs/architecture.md](docs/architecture.md).

## Requirements

- A Mac running the Rex server, macOS 14 or later. Tested with Rex 1.0.1.
- To build: Xcode 26 (Swift 6.2) and Node.js 24 with npm.
- To view: Rex for Mac or Rex for iPad, attached to that server.

## Install

```sh
git clone https://github.com/eshamay/rexidian.git
cd rexidian
make install          # builds, then installs to ~/.local
```

This puts the program at `~/.local/bin/rexidian` and its page at `~/.local/share/rexidian/`. Set `PREFIX` to install elsewhere, for example `make install PREFIX=/usr/local`. `make uninstall` removes both.

To open notes from a key binding, add this line to `~/.config/rex/init.lua`, using the path of your clone:

```lua
dofile("/path/to/rexidian/rex/rexidian.lua")
```

Then run `rex config reload`. **Option-Command-M** (`alt+cmd+m`) now opens a split on the right with a picker on the focused pane's folder. Type a path, or part of a note's name, and the list follows your typing; Enter opens the note in that split. If you installed with a different `PREFIX`, change `VIEWER` near the top of `rex/rexidian.lua`.

You can also run `rexidian note.md` in any Rex pane, or `rexidian` alone to start with the picker.

### Using a second Mac

Install Rexidian and load the Lua action on the Mac hosting the session. On the second Mac, you only need [rex/rexidian.lua](rex/rexidian.lua). Save it locally, add the same `dofile` line using its **local path**, and run `rex config reload` in a local terminal on that Mac. If you already have the shortcut, update the Lua file on the second Mac too.

[Rex for Mac runs shortcuts locally](https://www.superlogical.com/rex/docs/reference/lua#where-lua-runs). In a remote session, Option-Command-M asks the host to run its own `rexidian_open` action for the focused shell. The viewer, install path, and notes all belong to the host.

## Using it

| Key | Action |
|---|---|
| `j` / `k`, arrows, mouse wheel | Scroll |
| Space / `b`, `d` / `u` | Page, half page |
| `g` / `G` | Top, bottom |
| `o` | Outline: jump to a heading |
| `/`, then `n` / `N` | Search, next and previous match |
| Ctrl-O | Open another note with the picker |
| Drag, double click, triple click | Select text (copied when you let go) |
| `y` | Copy the selection again |
| Left / Backspace / `[`, Right / `]`, or the arrows at the top left | Back and forward between notes |
| `t`, `+` / `-` / `0` | Light or dark theme, text size |
| `?` | Show every key |
| `q` | Quit |

On the iPad, double tap selects a word, triple tap a paragraph, and later taps extend the selection. The full list of keys, gestures, and options is in [docs/usage.md](docs/usage.md). The Mac and iPad setups it was tested on, and known limits, are in [docs/compatibility.md](docs/compatibility.md).

## Development

```sh
make build    # web bundle + swift build -c release
make test     # Swift tests, then TypeScript type check and vitest
make run      # open fixtures/obsidian-sample.md
```

| Path | Contents |
|---|---|
| `Sources/RexidianTerminal` | Raw mode, pane size, input decoding (keys, SGR pixel mouse, paste), taps and drags, outline and search rows, OSC reports |
| `Sources/RexidianKitty` | Kitty graphics commands and replies; shared memory and PNG transport |
| `Sources/RexidianRender` | Offscreen WKWebView host, snapshots, tile layout, link resolution |
| `Sources/rexidian` | Command-line entry point and the viewer loop |
| `web/` | TypeScript web core: markdown-it with Obsidian syntax plugins, `obsidian.css`, and the `window.rexidian` bridge |
| `rex/` | Rex Lua action and key binding, and the `mdv` shell helper |
| `fixtures/obsidian-sample.md` | A note that uses every supported Markdown element |

`web/dist/fixture.html`, written by `make build`, is the sample note rendered with the stylesheet. Open it in a browser to check styling without Rex.

`rexidian FILE --export-png out.png` renders a whole note to a PNG without a terminal. The screenshots above were made that way.

## Contributing

Bug reports, ideas, and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) covers setup, the project's rules, and how pull requests are reviewed and merged. Ask questions in [Discussions](https://github.com/eshamay/rexidian/discussions), and report security problems privately as described in [SECURITY.md](SECURITY.md). Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).

## License

MIT; see [LICENSE](LICENSE). Bundled third-party code and its licenses are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Rexidian is an independent project. It isn't affiliated with or endorsed by Obsidian (Dynalist Inc.) or by Superlogical, the makers of Rex. "Obsidian" and "Rex" are their owners' names and are used here only to describe what Rexidian works with and resembles.
