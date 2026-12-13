---
title: Obsidian Sample
tags:
  - fixture
  - rexidian
aliases: [Sample Note]
created: 2026-12-09
status: draft
---

# Heading 1 — Obsidian Sample

Plain paragraph with **bold**, *italic*, ***bold italic***, ~~strikethrough~~, ==highlight==, `inline code`, and a footnote reference[^1]. An inline footnote follows.^[This is an inline footnote.]

A single newline here
continues the same paragraph (strict line breaks off renders this as one line).

Hidden comment next: %%this should not render%% — only this text shows.

## Heading 2

### Heading 3

#### Heading 4

##### Heading 5

###### Heading 6

## Links

- Wikilink: [[Some Note]]
- Wikilink with alias: [[Some Note|alias text]]
- Wikilink to heading: [[Some Note#A Heading]]
- Wikilink to block: [[Some Note#^block-id]]
- Unresolved link: [[Missing Note That Does Not Exist]]
- Markdown link: [Obsidian Help](https://help.obsidian.md)
- Bare URL: https://www.superlogical.com/rex/docs
- Tags: #fixture #nested/tag

A paragraph with a block id. ^block-id

## Lists

- Bullet one
- Bullet two
  - Nested bullet
    - Deeper nested bullet
- Bullet three

1. Ordered one
2. Ordered two
   1. Nested ordered
3. Ordered three

- [ ] Open task
- [x] Done task
- [ ] Task with **formatting** and [[link]]

## Blockquote

> A blockquote with a [link](https://example.com).
>
> Second paragraph in the quote.
> > Nested quote.

## Callouts

> [!note]
> Default note callout.

> [!tip] Custom title on a tip
> Tip body with `code`.

> [!warning]- Folded warning (collapsed by default)
> Hidden until expanded.

> [!info]+ Expanded info
> Body text.

> [!danger] Danger
> Body.

> [!question] Question
> > [!example] Nested example callout
> > Inside a question.

> [!abstract] Abstract
> [!todo], [!success], [!failure], [!bug], [!quote] also exist.

## Code

```python
def greet(name: str) -> str:
    """Return a greeting."""
    return f"Hello, {name}!"
```

```bash
rex split -b "$REX_BLOCK" --split=right -- rexidian notes.md
```

```
Plain fenced block, no language.
```

## Table

| Feature | Syntax | Notes |
| :--- | :---: | ---: |
| Highlight | `==x==` | OFM only |
| Wikilink | `[[x]]` | OFM only |
| Strike | `~~x~~` | GFM |

## Math

Inline math $e^{i\pi} + 1 = 0$ and block math:

$$
\int_0^1 x^2 \, dx = \frac{1}{3}
$$

## Mermaid

```mermaid
graph LR
  A[Markdown file] --> B[Renderer]
  B --> C[Rex pane]
```

## Embeds and images

![[Some Note]]

![[image.png|300]]

![Remote image alt text](https://obsidian.md/images/obsidian-logo-gradient.svg)

## Horizontal rule

---

Final paragraph after the rule.

[^1]: The footnote text, with a [link](https://example.com).
