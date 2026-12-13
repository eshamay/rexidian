// @vitest-environment happy-dom
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";
import { clearSearch, search, SEARCH_LAYER_ID, step } from "../src/search";

/**
 * happy-dom has no layout. Give each text range one box, at a y set by the
 * paragraph's data-test-y, and none inside [data-test-hidden].
 */
const original = Range.prototype.getClientRects;
function withLayout(): void {
  Range.prototype.getClientRects = function (this: Range) {
    const el = this.startContainer.parentElement;
    if (!el || el.closest("[data-test-hidden]")) return [] as unknown as DOMRectList;
    const y = Number(el.closest<HTMLElement>("[data-test-y]")?.dataset["testY"] ?? 0);
    return [new DOMRect(10, y, 40, 20)] as unknown as DOMRectList;
  };
}

function mount(source: string): HTMLElement {
  const root = document.createElement("div");
  root.innerHTML = renderNote(source);
  document.body.appendChild(root);
  root.querySelectorAll<HTMLElement>("p, li, h1, h2").forEach((el, i) => (el.dataset["testY"] = String(i * 100)));
  return root;
}

beforeEach(() => {
  document.body.innerHTML = "";
  clearSearch();
  withLayout();
});

afterEach(() => {
  Range.prototype.getClientRects = original;
});

describe("search", () => {
  it("finds every match ignoring case and draws one box per match", () => {
    const root = mount("Apple pie.\n\nAn apple a day.\n\nNo fruit here.");
    const r = search(root, "APPLE", 0);
    expect(r).toEqual({ count: 2, active: 0, y: 0 });
    const layer = document.getElementById(SEARCH_LAYER_ID);
    expect(layer?.children).toHaveLength(2);
    expect(layer?.querySelectorAll(".is-active")).toHaveLength(1);
  });

  it("starts at the first match at or below fromY", () => {
    const root = mount("cat one\n\ncat two\n\ncat three");
    expect(search(root, "cat", 150)).toEqual({ count: 3, active: 2, y: 200 });
    // Below the last match: wrap to the first.
    expect(search(root, "cat", 999).active).toBe(0);
  });

  it("n and N step and wrap", () => {
    const root = mount("cat one\n\ncat two\n\ncat three");
    search(root, "cat", 0);
    expect(step(1).active).toBe(1);
    expect(step(1).active).toBe(2);
    expect(step(1).active).toBe(0);
    expect(step(-1)).toEqual({ count: 3, active: 2, y: 200 });
  });

  it("matches across inline formatting", () => {
    const root = mount("a **bold** word");
    expect(search(root, "bold word", 0).count).toBe(1);
    expect(search(root, "a bold", 0).count).toBe(1);
  });

  it("never matches across two paragraphs", () => {
    const root = mount("ends here\n\nstarts there");
    expect(search(root, "herestarts", 0).count).toBe(0);
    expect(search(root, "here", 0).count).toBe(2);  // "here" and "t-here"
  });

  it("skips hidden matches and KaTeX's MathML copy", () => {
    const root = mount("x shown\n\n> [!note]- Folded\n> x hidden\n\nformula $x^2$");
    root.querySelector(".callout-content")?.setAttribute("data-test-hidden", "");
    const r = search(root, "x", 0);
    // "x shown" and the formula's visible x; not the folded one, not the MathML annotation.
    expect(r.count).toBe(2);
  });

  it("an empty query or no match clears the highlight", () => {
    const root = mount("Apple.");
    search(root, "apple", 0);
    expect(search(root, "", 0)).toEqual({ count: 0, active: -1, y: -1 });
    expect(document.getElementById(SEARCH_LAYER_ID)).toBeNull();
    expect(search(root, "zebra", 0).count).toBe(0);
    expect(step(1).active).toBe(-1);
  });
});
