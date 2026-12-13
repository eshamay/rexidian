import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";

const fixture = readFileSync(join(__dirname, "../../fixtures/obsidian-sample.md"), "utf8");

describe("renderNote", () => {
  it("wraps output in Obsidian's Reading view containers", () => {
    const html = renderNote("# Title");
    expect(html.startsWith('<div class="markdown-rendered"><div class="sizer">')).toBe(true);
    expect(html).toContain("<h1>Title</h1>");
  });

  it("renders a single newline as <br> (strictLineBreaks off)", () => {
    expect(renderNote("one\ntwo")).toContain("one<br>\ntwo");
  });

  it("renders ==highlight== as <mark>", () => {
    expect(renderNote("a ==b== c")).toContain("<mark>b</mark>");
  });

  it("renders footnotes", () => {
    const html = renderNote("x[^1]\n\n[^1]: note");
    expect(html).toContain('class="footnote-ref"');
    expect(html).toContain('class="footnotes"');
  });

  it("renders GFM tables", () => {
    expect(renderNote("| a | b |\n|---|---|\n| 1 | 2 |")).toContain("<table>");
  });

  it("renders the sample fixture without throwing", () => {
    const html = renderNote(fixture);
    expect(html.length).toBeGreaterThan(1000);
  });
});
