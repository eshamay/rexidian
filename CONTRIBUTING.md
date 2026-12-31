# Contributing to Rexidian

Thanks for helping. Rexidian is a small project with one maintainer, so this page sets out how changes get in and what a pull request needs before it can merge.

By taking part you agree to the [code of conduct](CODE_OF_CONDUCT.md). To report a security problem, follow [SECURITY.md](SECURITY.md) instead of opening an issue.

## Ways to help

- **Report a bug.** Open an issue with the bug report form. Include your Rexidian and Rex versions, which client you used (Rex for Mac or Rex for iPad), and the output of a run with `--log FILE`. A short note that shows the problem helps a lot.
- **Suggest a feature or ask a question.** Start a thread in [Discussions](https://github.com/eshamay/rexidian/discussions). Check [ROADMAP.md](ROADMAP.md) first; it lists what's already planned.
- **Send a pull request.** Small fixes (a typo, a rendering bug with a clear cause) can go straight to a PR. For anything larger, such as a new feature, a new key, a new dependency, or a change to how rendering works, open an issue first so we can agree on the approach before you spend time on it.

Issues labeled [`good first issue`](https://github.com/eshamay/rexidian/labels/good%20first%20issue) are a good place to start.

## Setting up

You need:

- A Mac with macOS 14 or later
- Xcode 26 (Swift 6.2 or later)
- Node.js 24 with npm
- [Rex](https://www.superlogical.com/rex) 1.0.1, to try changes in a real pane. You can build and test without it.

```sh
git clone https://github.com/<you>/rexidian.git   # your fork
cd rexidian
make build    # web bundle + swift build -c release
make test     # Swift tests, then TypeScript type check and vitest
make run      # open fixtures/obsidian-sample.md in the current pane
```

`make install` puts your build in `~/.local` (set `PREFIX` to use another place). The README's [Development](README.md#development) section maps the source folders.

Two ways to check rendering without Rex:

- `web/dist/fixture.html`, written by `make build`, is the sample note with the stylesheet. Open it in a browser.
- `.build/release/rexidian NOTE.md --export-png out.png` renders a whole note to a PNG.

## Project rules

These keep Rexidian working in Rex, especially on the iPad, and keep it looking like Obsidian. A PR that breaks one will be asked to change.

- **The web core doesn't know about Rex.** Code in `web/` renders Markdown to HTML and nothing else. The Swift side talks to it only through `window.rexidian`, defined in `web/src/index.ts`. Add to that interface rather than reaching into the page another way.
- **Follow the design rules in [docs/architecture.md](docs/architecture.md#design-rules).** They come from measuring Rex: never clear the screen with ED 2 while images are stored, scroll by placing crops instead of sending new images, keep tiles small and under the image budget, use fresh image ids for each layout, and don't use `requestAnimationFrame` or CSS transitions in the page. Comments that cite S1–S8 refer to the measurements in that doc.
- **Styling matches Obsidian's default theme.** Values in `web/src/styles/obsidian.css` and `Sources/RexidianTerminal/ObsidianPalette.swift` copy Obsidian's own. When you change or add one, say in the PR where it came from: the Obsidian version, and the selector or CSS variable. Don't change a value just because it looks better.
- **Strict checking stays on.** Swift builds with Swift 6 strict concurrency, and TypeScript with strict `tsc` settings. Fix warnings rather than silencing them.
- **Keys are listed in two places.** When you add or change a key or gesture, update `Sources/RexidianTerminal/KeyHelp.swift` (the `?` screen) and the tables in [docs/usage.md](docs/usage.md) in the same PR. `KeyHelpTests` fails when a reading-view key is missing from `KeyHelp`.
- **New dependencies need an issue first.** Everything in `web/` is bundled into the page, so each package adds size and a license to track. A new runtime dependency also needs an entry in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Tests

Every change that touches behavior needs tests:

- Swift: [swift-testing](https://github.com/swiftlang/swift-testing) tests in `Tests/`, one folder per module.
- Web core: [vitest](https://vitest.dev) tests in `web/test/`.
- New Markdown syntax: also add an example to `fixtures/obsidian-sample.md`, the note that shows every supported element.

`make test` must pass before you open a PR. CI runs the same checks.

Some things can only be checked by eye in Rex: scrolling, selection, taps, and the outline and search rows. If your change affects them, try it in a Rex pane on the Mac and, if you can, on an iPad, and say what you tried in the PR. Run with `--log FILE` and paste anything relevant.

### Testing the Rex shortcut

- `make test-rex` uses the Rex CLI to load the shortcut with different home folders for the two Macs. It opens no panes.
- `make test-rex-session` also needs Python 3, an installed viewer and a running Rex server with the action loaded. Run it on the host Mac. It creates and closes disposable sessions, simulates the client Lua context, and checks the real split, picker, outline, scroll position and return to the shell.

For [two-Mac acceptance](Tests/Rex/OpenNote.feature), use the physical shortcut and watch the images on the second Mac. Text captures can read the outline and search bar but can't show whether the client painted the note. Record both Rex versions and the first step that fails.

In a fresh test tab on the host, run the following to prepare the note. For the same-name scenario, open another shell in the printed City folder and return focus to the first shell.

```sh
work=$(mktemp -d) && mkdir "$work/Harbor" "$work/City" && cd "$work/Harbor" && {
  printf '# City 42\n' > ../City/Trip.md
  printf '# Harbor 17\n\n' > Trip.md
  for n in {1..200}; do printf 'Entry %s\n\n' "$n"; done >> Trip.md
  printf '## Dock 93\n' >> Trip.md
  printf 'Second shell folder: %s/City\n' "$work"
}
```

## Changelog

[CHANGELOG.md](CHANGELOG.md) follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). If your change is something a user would notice (a feature, a key, an option, a behavior, or a bug fix), add one line under `## [Unreleased]` in the right section: Added, Changed, Deprecated, Removed, Fixed, or Security. Write it for users, not developers. Refactors, test changes, and CI changes don't get a line.

## Pull requests

1. Fork the repository and create a branch from `main`.
2. Make your change, with tests and a changelog line if it needs one.
3. Run `make test`.
4. Open a pull request against `main` and fill in the template.

What happens next:

- **CI runs two required checks:** `web` (type check, vitest, bundle) and `swift` (release build, Swift tests). On a first-time contributor's PR, CI waits until the maintainer approves the run.
- **Nothing reaches `main` without a pull request with both checks passing.** That includes the maintainer's own changes. Your branch must be up to date with `main` before it merges; the **Update branch** button does that.
- **Review comments must be resolved** before merging.
- **PRs are squash-merged**, so your PR becomes one commit on `main` and its title becomes the commit message. Write the title as a short imperative sentence, for example "Fix wikilinks with a heading anchor". Keep each PR to one change.
- Signed commits are welcome but not required. GitHub signs the squash commit.

## License

Rexidian is released under the [MIT License](LICENSE). By submitting a pull request, you agree that your contribution is licensed under the same terms.
