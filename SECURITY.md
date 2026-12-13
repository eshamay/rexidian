# Security policy

## Supported versions

Security fixes go into the latest release. Before 1.0, only the newest 0.x version is supported.

| Version | Supported |
|---|---|
| 0.1.x | Yes |

## Reporting a vulnerability

Please don't report security problems in public issues, discussions, or pull requests.

Report them privately through GitHub: open the repository's **Security** tab and choose **Report a vulnerability** ([direct link](https://github.com/eshamay/rexidian/security/advisories/new)). Only the maintainer can see the report.

Include:

- The Rexidian version (`rexidian --version`), the Rex version, and your macOS version
- What an attacker could do, and what they need first (for example, a note the user opens, or access to the Rex server)
- Steps or a sample file that show the problem

You should get a reply within a week. Once a fix is ready, it ships in a new release with a line under **Security** in [CHANGELOG.md](CHANGELOG.md), and the advisory is published. You'll be credited unless you ask not to be.

## Scope

Rexidian renders Markdown files in a web view with no window and draws the result in a Rex terminal pane. Examples of problems that belong here:

- A note that runs script, loads remote content, or reads files it shouldn't when opened
- Escape sequences in a note that reach the terminal
- Problems in bundled third-party code that Rexidian is exposed to

Problems in Rex itself go to its makers, Superlogical.
