import { describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";
import { splitFrontmatter } from "../src/markdown/frontmatter";

describe("frontmatter", () => {
  it("renders a Properties block instead of hr + text", () => {
    const html = renderNote("---\ntitle: Hello\ntags:\n  - a\n  - b/c\naliases: [One]\ndone: true\ncount: 3\ncreated: 2026-12-09\n---\n\nBody");
    expect(html).toContain('class="metadata-container"');
    expect(html).toContain('data-property-key="title"');
    expect(html).toContain("Hello");
    expect(html).not.toContain("<hr");
    expect(html).not.toContain("title: Hello");
    expect(html).toContain('data-property-type="tags"');
    expect(html).toContain('<div class="multi-select-pill is-tag"><div class="multi-select-pill-content"><span>b/c</span>');
    expect(html).toContain('data-property-key="aliases" data-property-type="multitext"');
    expect(html).toContain('type="checkbox" disabled checked');
    expect(html).toContain('data-property-type="number"');
    expect(html).toContain('data-property-type="date"');
    expect(html).toContain("<p>Body</p>");
  });

  it("hides the block when there are no properties", () => {
    expect(renderNote("---\n---\n\nBody")).not.toContain("metadata");
    expect(renderNote("---\n\n---\n\nBody")).not.toContain("metadata");
    expect(renderNote("---\n# only a comment\n---\nBody")).not.toContain("metadata-container");
  });

  it("leaves a mid-document --- alone", () => {
    const html = renderNote("Text\n\n---\n\nMore");
    expect(html).toContain("<hr>");
    expect(html).not.toContain("metadata");
  });

  it("flags invalid YAML without dumping it", () => {
    const html = renderNote("---\nkey: [unclosed\n---\nBody");
    expect(html).toContain("Invalid properties");
    expect(html).not.toContain("unclosed");
  });

  it("escapes property values", () => {
    expect(renderNote("---\nx: <b>hi</b>\n---\n")).toContain("&lt;b&gt;hi&lt;/b&gt;");
  });

  it("splitFrontmatter returns the body and parsed data", () => {
    const fm = splitFrontmatter("---\na: 1\n---\nrest\n");
    expect(fm.data).toEqual({ a: 1 });
    expect(fm.body).toBe("rest\n");
    expect(splitFrontmatter("no block").data).toBeNull();
  });
});
