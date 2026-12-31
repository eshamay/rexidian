# Compatibility

## Tested setups

Rexidian 0.1.0 and 0.1.1 were built and tested on one Rex server with two kinds of clients.

| Part | Version and details |
|---|---|
| Rex server | 1.0.1 (API revision 31), on the Mac below |
| Mac | MacBook Pro, Apple silicon (model identifier Mac15,11), macOS 26.7 |
| Rex for Mac | 1.0.0, on the built-in Retina display (2×), an external Full HD display (1×), and an external 4K display (2×) |
| Rex for iPad | 1.0.1, attached to the Mac's server over Tailscale, in portrait and landscape, with the on-screen keyboard and with the full keyboard docked |
| Build tools | Xcode 26.2 (Swift 6.2.3), Node.js 24 |

Each client reports its own pane size in cells and pixels, for example 11×21 px cells on a 1× display, 42 px rows on Retina, and 16×30 px cells on the iPad. When you switch devices, the pane takes the size of the client that typed last, and Rexidian renders again at the new size.

Checked on both devices: the look of the reading view in light and dark, scrolling (keys, wheel, trackpad, finger), zoom, the theme switch, live reload, callout folding, links and back/forward, selection and copy, the outline, and search.

Rexidian 0.2.0, 0.3.0, and 0.4.0 were tested on the same setup. Their new features (the back/forward header, Left / Right, the in-pane picker with Ctrl-O, and the `?` key list) were tried on the Mac, not yet on the iPad.

### Two Macs with different home folders

The [remote shortcut test](../Tests/Rex/OpenNote.feature) passed on two Macs running Rex 1.0.1 (server API revision 31) over Tailscale. With the Lua action loaded on both Macs, Option-Command-M opened a focused picker to the right of the remote shell. The reader selected the host's note, used `G` and `g` to see the last and first headings, then pressed `q` to return to the shell. The local comparison used the CLI action with the same note.

## Requirements

- **The Rex server must run on a Mac.** Rexidian renders with WebKit (WKWebView) on the machine where it runs, which is the Rex server host. macOS 14 or later.
- **Clients must draw kitty graphics.** Rex for Mac and Rex for iPad do. Other terminals that support the kitty graphics protocol may work but weren't tested; a terminal without it gets a message saying so.
- Rex itself was tested only at 1.0.1. Later versions will probably work, since Rexidian uses standard terminal features: kitty graphics, SGR mouse reports with pixel positions (mode 1016), OSC 52 for the clipboard, and OSC 7501 for the tab status.

## Known limits

- **iPad selection is by taps.** Rex for iPad doesn't pass finger drags to programs: a drag scrolls, and a long press starts Rex's own text selection, which can't see Rexidian's page. Use a double tap (word) or triple tap (paragraph), then tap to extend.
- **A docked iPad keyboard covers the bottom of the pane.** Rex for iPad doesn't make the pane smaller for the keyboard; it shifts its view to keep the text cursor visible. Rexidian keeps its hidden cursor at the top so the note stays put, and lets the note scroll past its end so the last lines can move above the keyboard. When another pane has focus, the iPad may shift the whole view and hide the top of the note instead.
- **Web links open on the Mac** unless Remote Control is turned on in the Rex app (Settings > General), because opening a link on the device you're using needs `rex open`.
- **No Cmd-C.** Programs in a terminal can't tell Cmd-C from C, so the copy key is `y` (and every selection is copied as soon as it's made).
- **Images are kept within Rex's image memory.** Rex keeps about 128 MiB of images per terminal and drops the oldest first. Rexidian stays under 100 MiB by keeping only the tiles near the view. Very fast scrolling through a long note can lag for a moment while new tiles are drawn.
- **Read only.** Editing is planned; see the [roadmap](../ROADMAP.md).
