// @vitest-environment happy-dom
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";
import {
  caretAt,
  caretFromViewportPoint,
  clearSelection,
  currentSelection,
  extendTo,
  HIGHLIGHT_LAYER_ID,
  selectBetween,
  selectBlockAt,
  selectedText,
  selectWordAt,
  textRects,
} from "../src/selection";

type CaretDoc = { caretRangeFromPoint?: (x: number, y: number) => Range | null };

function mount(source: string): HTMLElement {
  const root = document.createElement("div");
  root.id = "rexidian-root";
  root.innerHTML = renderNote(source);
  document.body.appendChild(root);
  return root;
}

function textNode(root: HTMLElement, contains: string): Text {
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  for (let n = walker.nextNode(); n; n = walker.nextNode()) {
    if (n.textContent?.includes(contains)) return n as Text;
  }
  throw new Error(`no text node containing ${contains}`);
}

beforeEach(() => {
  document.body.innerHTML = "";
  clearSelection();
});

afterEach(() => {
  delete (document as unknown as CaretDoc).caretRangeFromPoint;
});

describe("selection", () => {
  it("selects from anchor to focus across paragraphs and returns the text", () => {
    const root = mount("First paragraph here.\n\nSecond one there.");
    const a = textNode(root, "First");
    const b = textNode(root, "Second");
    const text = selectBetween(root, { node: a, offset: 6 }, { node: b, offset: 6 });
    expect(text).toContain("paragraph here.");
    expect(text).toContain("Second");
    expect(text.startsWith("First")).toBe(false);
    // The page draws its own highlight and drops the native selection.
    expect(document.getElementById(HIGHLIGHT_LAYER_ID)).not.toBeNull();
    expect(window.getSelection()?.rangeCount ?? 0).toBe(0);
  });

  it("highlights only the selected part of each text node", () => {
    const root = mount("Alpha beta gamma.\n\nDelta epsilon.");
    const a = textNode(root, "Alpha");
    const d = textNode(root, "Delta");
    const range = document.createRange();
    range.setStart(a, 6);
    range.setEnd(d, 5);
    const measured: string[] = [];
    const original = Range.prototype.getClientRects;
    Range.prototype.getClientRects = function (this: Range) {
      measured.push(this.toString());
      return [new DOMRect(10, 20, 30, 16)] as unknown as DOMRectList;
    };
    let rects: DOMRect[];
    try {
      rects = textRects(range);
    } finally {
      Range.prototype.getClientRects = original;
    }
    // The newline between the paragraphs is measured too; in a real layout
    // collapsed white space has no boxes, so it adds nothing.
    const words = measured.filter((s) => s.trim() !== "");
    expect(words).toEqual(["beta gamma.", "Delta"]);
    expect(rects).toHaveLength(measured.length);
    expect(rects[0]?.top).toBe(20 + window.scrollY);
  });

  it("skips KaTeX MathML when highlighting", () => {
    const root = mount("Energy $E = mc^2$ here.");
    const range = document.createRange();
    range.selectNodeContents(root);
    const measured: string[] = [];
    const original = Range.prototype.getClientRects;
    Range.prototype.getClientRects = function (this: Range) {
      measured.push(this.toString());
      return [] as unknown as DOMRectList;
    };
    try {
      textRects(range);
    } finally {
      Range.prototype.getClientRects = original;
    }
    const annotation = root.querySelector(".katex-mathml annotation")?.textContent ?? "";
    expect(annotation).not.toBe("");
    expect(measured).not.toContain(annotation);
  });

  it("handles a backward drag (focus before anchor)", () => {
    const root = mount("Alpha beta gamma.");
    const t = textNode(root, "Alpha");
    expect(selectBetween(root, { node: t, offset: 10 }, { node: t, offset: 6 })).toBe("beta");
  });

  it("returns empty text for a collapsed selection", () => {
    const root = mount("Alpha beta.");
    const t = textNode(root, "Alpha");
    expect(selectBetween(root, { node: t, offset: 3 }, { node: t, offset: 3 })).toBe("");
  });

  it("restores KaTeX MathML after reading the text", () => {
    const root = mount("Energy $E = mc^2$ here.");
    const mathml = root.querySelector<HTMLElement>(".katex-mathml");
    expect(mathml).not.toBeNull();
    const start = textNode(root, "Energy");
    const end = textNode(root, "here");
    selectBetween(root, { node: start, offset: 0 }, { node: end, offset: end.length });
    expect(mathml?.style.display).toBe("");
  });

  it("clearSelection removes the highlight", () => {
    const root = mount("Alpha beta.");
    const t = textNode(root, "Alpha");
    selectBetween(root, { node: t, offset: 0 }, { node: t, offset: 5 });
    clearSelection();
    expect(document.getElementById(HIGHLIGHT_LAYER_ID)).toBeNull();
    const sel = window.getSelection();
    expect(sel ? selectedText(sel, root) : "").toBe("");
  });

  it("a new selection replaces the old highlight", () => {
    const root = mount("Alpha beta.");
    const t = textNode(root, "Alpha");
    selectBetween(root, { node: t, offset: 0 }, { node: t, offset: 5 });
    selectBetween(root, { node: t, offset: 6 }, { node: t, offset: 10 });
    expect(document.querySelectorAll(`#${HIGHLIGHT_LAYER_ID}`)).toHaveLength(1);
  });

  it("selects the word at a caret", () => {
    const root = mount("Alpha beta gamma.");
    const t = textNode(root, "Alpha");
    expect(selectWordAt(root, { node: t, offset: 7 })).toBe("beta");
    expect(selectWordAt(root, { node: t, offset: 6 })).toBe("beta");  // first letter
    expect(selectWordAt(root, { node: t, offset: 0 })).toBe("Alpha");
    expect(selectWordAt(root, { node: t, offset: 5 })).toBe("Alpha");  // the space after a word: that word
    expect(selectWordAt(root, { node: t, offset: 16 })).toBe("gamma");  // the period after "gamma"
  });

  it("selects the word at the end of a text node", () => {
    const root = mount("Alpha beta");
    const t = textNode(root, "Alpha");
    expect(selectWordAt(root, { node: t, offset: t.length })).toBe("beta");
  });

  it("selects the paragraph or list item at a caret", () => {
    const root = mount("First **bold** paragraph.\n\n- item one\n- item two");
    const bold = textNode(root, "bold");
    expect(selectBlockAt(root, { node: bold, offset: 1 })).toBe("First bold paragraph.");
    const item = textNode(root, "item two");
    expect(selectBlockAt(root, { node: item, offset: 2 })).toBe("item two");
  });

  it("extends the selection at the end nearer the caret", () => {
    const root = mount("Alpha beta gamma delta.");
    const t = textNode(root, "Alpha");
    expect(selectWordAt(root, { node: t, offset: 7 })).toBe("beta");
    expect(extendTo(root, { node: t, offset: 16 })).toBe("beta gamma");  // after: end moves
    expect(extendTo(root, { node: t, offset: 0 })).toBe("Alpha beta gamma");  // before: start moves
    expect(currentSelection()?.start.offset).toBe(0);
  });

  it("a tap on the selection's start keeps the selection", () => {
    const root = mount("Alpha beta gamma.");
    const t = textNode(root, "Alpha");
    selectWordAt(root, { node: t, offset: 7 });
    expect(extendTo(root, { node: t, offset: 6 })).toBe("beta");
    expect(currentSelection()).not.toBeNull();
  });

  it("extend does nothing without a selection", () => {
    const root = mount("Alpha beta.");
    const t = textNode(root, "Alpha");
    expect(extendTo(root, { node: t, offset: 3 })).toBe("");
    expect(document.getElementById(HIGHLIGHT_LAYER_ID)).toBeNull();
  });

  it("clearing forgets the selection", () => {
    const root = mount("Alpha beta.");
    const t = textNode(root, "Alpha");
    selectWordAt(root, { node: t, offset: 1 });
    clearSelection();
    expect(currentSelection()).toBeNull();
  });

  it("uses caretRangeFromPoint in viewport coordinates", () => {
    const root = mount("Alpha beta.");
    const t = textNode(root, "Alpha");
    const seen: Array<[number, number]> = [];
    (document as unknown as CaretDoc).caretRangeFromPoint = (x, y) => {
      seen.push([x, y]);
      const r = document.createRange();
      r.setStart(t, 2);
      return r;
    };
    const caret = caretFromViewportPoint(document, 12, 34);
    expect(seen).toEqual([[12, 34]]);
    expect(caret?.node).toBe(t);
    expect(caret?.offset).toBe(2);
  });

  it("moves a point in the side margins into the text column", () => {
    const root = mount("Alpha beta.");
    const sizer = root.querySelector<HTMLElement>(".sizer");
    expect(sizer).not.toBeNull();
    if (!sizer) return;
    sizer.getBoundingClientRect = () => new DOMRect(300, 0, 700, 500);
    const xs: number[] = [];
    (document as unknown as CaretDoc).caretRangeFromPoint = (x) => {
      xs.push(x);
      return null;
    };
    caretAt(root, 20, 10);
    caretAt(root, 1200, 10);
    caretAt(root, 500, 10);
    expect(xs).toEqual([301, 999, 500]);
  });

  it("snaps a point that misses the note to the start or end of the note", () => {
    const root = mount("Alpha beta.");
    (document as unknown as CaretDoc).caretRangeFromPoint = () => null;
    const top = caretAt(root, 5, -100);
    expect(top).toEqual({ node: root, offset: 0 });
    const bottom = caretAt(root, 5, 100000);
    expect(bottom).toEqual({ node: root, offset: root.childNodes.length });
  });

  it("snaps a caret outside the note to the note", () => {
    const root = mount("Alpha beta.");
    const outside = document.createElement("p");
    outside.textContent = "outside";
    document.body.appendChild(outside);
    (document as unknown as CaretDoc).caretRangeFromPoint = () => {
      const r = document.createRange();
      r.setStart(outside.firstChild as Text, 1);
      return r;
    };
    expect(caretAt(root, 5, 100000).node).toBe(root);
  });
});
