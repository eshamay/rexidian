import { describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";

describe("callouts", () => {
  it("renders the Obsidian callout structure with a default title", () => {
    const html = renderNote("> [!note]\n> Body text");
    expect(html).toContain('<div class="callout" data-callout="note">');
    expect(html).toContain('<div class="callout-title"><div class="callout-icon"><svg');
    expect(html).toContain('<div class="callout-title-inner">Note</div>');
    expect(html).toContain('<div class="callout-content"><p>Body text</p>\n</div></div>');
    expect(html).not.toContain("<blockquote");
    expect(html).not.toContain("[!note]");
  });

  it("uses a custom title and keeps inline formatting in it", () => {
    const html = renderNote("> [!tip] A **bold** title\n> Body");
    expect(html).toContain('<div class="callout-title-inner">A <strong>bold</strong> title</div>');
    expect(html).toContain("lucide-flame");
  });

  it("is case-insensitive and keeps aliases in data-callout", () => {
    const html = renderNote("> [!WARNING] Careful\n> x\n\n> [!Hint]\n> y");
    expect(html).toContain('data-callout="warning"');
    expect(html).toContain('data-callout="hint"');
    expect(html).toContain("<div class=\"callout-title-inner\">Hint</div>");
  });

  it("falls back to the note look for unknown types", () => {
    const html = renderNote("> [!madeup] Hi\n> x");
    expect(html).toContain('data-callout="madeup"');
    expect(html).toContain("lucide-pencil");
    expect(html).toContain(">Hi</div>");
  });

  it("collapsed and expanded fold markers", () => {
    const closed = renderNote("> [!warning]- Folded\n> hidden");
    expect(closed).toContain('class="callout is-collapsible is-collapsed"');
    expect(closed).toContain('data-callout-fold="-"');
    expect(closed).toContain('<div class="callout-fold"><svg');
    const open = renderNote("> [!info]+ Open\n> shown");
    expect(open).toContain('class="callout is-collapsible"');
    expect(open).not.toContain("is-collapsed");
    expect(open).toContain('data-callout-fold="+"');
  });

  it("nests callouts", () => {
    const html = renderNote("> [!question] Outer\n> > [!example] Inner\n> > Inside");
    expect(html.match(/class="callout"/g)).toHaveLength(2);
    expect(html.indexOf('data-callout="example"')).toBeGreaterThan(html.indexOf('data-callout="question"'));
    expect(html).toContain("<p>Inside</p>");
    expect(html.match(/<div/g)?.length).toBe(html.match(/<\/div>/g)?.length);
  });

  it("keeps ordinary blockquotes and later content", () => {
    const html = renderNote("> plain quote\n\n> [!note] T\n> body\n\nafter");
    expect(html).toContain("<blockquote>");
    expect(html).toContain("<p>after</p>");
  });

  it("supports a title-only callout and multi-paragraph content", () => {
    const html = renderNote("> [!bug] Only title");
    expect(html).toContain(">Only title</div>");
    expect(html).toContain('<div class="callout-content">');
    const multi = renderNote("> [!note]\n> one\n>\n> two");
    expect(multi).toContain("<p>one</p>");
    expect(multi).toContain("<p>two</p>");
  });
});
