// @vitest-environment happy-dom
import { beforeEach, describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";
import { listHeadings } from "../src/outline";

/** happy-dom has no layout, so give every element one box at a y taken from data-test-y (or 0). */
function withLayout(root: HTMLElement): void {
  for (const el of Array.from(root.querySelectorAll<HTMLElement>("*"))) {
    const y = Number(el.dataset["testY"] ?? 0);
    const hidden = el.closest("[data-test-hidden]") !== null;
    el.getClientRects = () => (hidden ? [] : [new DOMRect(0, y, 100, 20)]) as unknown as DOMRectList;
    el.getBoundingClientRect = () => new DOMRect(0, y, 100, 20);
  }
}

function mount(source: string, inlineTitle?: string): HTMLElement {
  const root = document.createElement("div");
  root.innerHTML = renderNote(source, inlineTitle ? { inlineTitle } : {});
  document.body.appendChild(root);
  return root;
}

beforeEach(() => {
  document.body.innerHTML = "";
});

describe("listHeadings", () => {
  it("lists headings with level, text and y, skipping the inline title", () => {
    const root = mount("# One\n\ntext\n\n## Two *em*\n\n### Three", "Title");
    const hs = Array.from(root.querySelectorAll<HTMLElement>("h1, h2, h3"));
    hs.forEach((h, i) => (h.dataset["testY"] = String(i * 100)));
    withLayout(root);
    expect(listHeadings(root)).toEqual([
      { level: 1, text: "One", y: 100 },
      { level: 2, text: "Two em", y: 200 },
      { level: 3, text: "Three", y: 300 },
    ]);
  });

  it("leaves out headings with no boxes (inside a folded callout)", () => {
    const root = mount("## Shown\n\n> [!note]- Folded\n> ### Hidden\n> body");
    const hidden = Array.from(root.querySelectorAll("h3")).find((h) => h.textContent === "Hidden");
    expect(hidden).toBeDefined();
    hidden?.setAttribute("data-test-hidden", "");
    withLayout(root);
    expect(listHeadings(root).map((h) => h.text)).toEqual(["Shown"]);
  });
});
