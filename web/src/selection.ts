/**
 * Text selection for drag-to-select. The host reports a drag as two points in
 * document coordinates; the page turns each into a caret, selects the text
 * between them (WebKit paints it with the `::selection` style), and returns
 * the selected text for the clipboard.
 */

export interface Caret {
  node: Node;
  offset: number;
}

interface CaretDocument {
  caretRangeFromPoint?(x: number, y: number): Range | null;
  caretPositionFromPoint?(x: number, y: number): { offsetNode: Node; offset: number } | null;
}

/** The caret at a viewport point: WebKit's `caretRangeFromPoint`, or the standard `caretPositionFromPoint`. */
export function caretFromViewportPoint(doc: Document, x: number, y: number): Caret | null {
  const d = doc as unknown as CaretDocument;
  if (typeof d.caretRangeFromPoint === "function") {
    const range = d.caretRangeFromPoint(x, y);
    return range ? { node: range.startContainer, offset: range.startOffset } : null;
  }
  if (typeof d.caretPositionFromPoint === "function") {
    const pos = d.caretPositionFromPoint(x, y);
    return pos ? { node: pos.offsetNode, offset: pos.offset } : null;
  }
  return null;
}

/**
 * The caret at a document point (CSS px from the page's top-left). Hit testing
 * works in viewport coordinates, so the page scrolls the point into view
 * first. A point outside the note (the margin below the last line, or a miss)
 * snaps to the start or end of `container`, whichever is nearer.
 */
export function caretAt(container: HTMLElement, x: number, y: number): Caret {
  window.scrollTo(0, Math.max(0, y - 40));
  // A point in the side margins means the start or end of that line, as in
  // Obsidian, so bring x into the text column before hit testing.
  const column = (container.querySelector(".sizer") ?? container).getBoundingClientRect();
  if (column.width > 2) x = Math.min(Math.max(x, column.left + 1), column.right - 1);
  const caret = caretFromViewportPoint(document, x, y - window.scrollY);
  if (caret && container.contains(caret.node)) return caret;
  const rect = container.getBoundingClientRect();
  const middle = rect.top + window.scrollY + rect.height / 2;
  return y < middle ? { node: container, offset: 0 } : { node: container, offset: container.childNodes.length };
}

/**
 * Selects from `anchor` to `focus` (either order), shows the highlight, and
 * returns the selected text.
 *
 * WebKit paints a selection across the gaps between lines and blocks, out to
 * the page edges; Obsidian (Chromium) highlights only the text. So the text
 * is read from a real selection, the highlight is drawn as boxes over each
 * selected line of text, and the real selection is removed.
 */
export function selectBetween(container: HTMLElement, anchor: Caret, focus: Caret): string {
  clearSelection();
  const selection = window.getSelection();
  if (!selection) return "";
  selection.setBaseAndExtent(anchor.node, anchor.offset, focus.node, focus.offset);
  const text = selectedText(selection, container);
  if (text && selection.rangeCount > 0) {
    const range = selection.getRangeAt(0);
    current = {
      start: { node: range.startContainer, offset: range.startOffset },
      end: { node: range.endContainer, offset: range.endOffset },
    };
    paintHighlight(range);
  }
  selection.removeAllRanges();
  return text;
}

/** The highlighted range, start before end, or null when nothing is selected. */
let current: { start: Caret; end: Caret } | null = null;

export function currentSelection(): { start: Caret; end: Caret } | null {
  return current;
}

/**
 * Moves the nearer end of the selection to `caret`, like Shift-click: a caret
 * before the selection becomes its start, anything else its end. With no
 * selection, nothing happens and the result is "".
 */
export function extendTo(container: HTMLElement, caret: Caret): string {
  if (!current) return "";
  const { start, end } = current;
  const range = document.createRange();
  range.setStart(start.node, start.offset);
  range.setEnd(end.node, end.offset);
  const before = range.comparePoint(caret.node, caret.offset) < 0;
  const [from, to] = before ? [caret, end] : [start, caret];
  // A tap on the selection's start would shrink it to nothing; keep it instead.
  const next = document.createRange();
  next.setStart(from.node, from.offset);
  next.setEnd(to.node, to.offset);
  if (next.collapsed) return selectBetween(container, start, end);
  return selectBetween(container, from, to);
}

/** Selects the word at `caret` (or the single character there, if it isn't in a word). */
export function selectWordAt(container: HTMLElement, caret: Caret): string {
  const node = caret.node;
  if (node.nodeType !== Node.TEXT_NODE) return "";
  const text = node.textContent ?? "";
  if (text === "") return "";
  const at = Math.min(caret.offset, text.length - 1);
  const segments = Array.from(new Intl.Segmenter(undefined, { granularity: "word" }).segment(text));
  const i = segments.findIndex((s) => at >= s.index && at < s.index + s.segment.length);
  // A caret on a space or punctuation (a tap between words) takes the word
  // before it, else the word after it, as iOS does.
  const pick = [segments[i], segments[i - 1], segments[i + 1]].find((s) => s?.isWordLike) ?? segments[i];
  if (!pick) return "";
  return selectBetween(container, { node, offset: pick.index }, { node, offset: pick.index + pick.segment.length });
}

/** Blocks a triple click selects whole, as Obsidian selects a paragraph. */
const BLOCKS = "p, li, h1, h2, h3, h4, h5, h6, td, th, pre, dt, dd, figcaption, .callout-title, .metadata-property";

/** Selects the paragraph (or list item, heading, table cell, code block) at `caret`. */
export function selectBlockAt(container: HTMLElement, caret: Caret): string {
  const start = caret.node instanceof Element ? caret.node : caret.node.parentElement;
  const block = start?.closest(BLOCKS);
  const target = block && container.contains(block) ? block : start;
  if (!target || !container.contains(target)) return "";
  return selectBetween(container, { node: target, offset: 0 }, { node: target, offset: target.childNodes.length });
}

export const HIGHLIGHT_LAYER_ID = "rexidian-selection";

/** Rectangles (document CSS px) covering the text of `range`, one or more per line. */
export function textRects(range: Range): DOMRect[] {
  const rects: DOMRect[] = [];
  const rootNode = range.commonAncestorContainer;
  const walker = document.createTreeWalker(rootNode, NodeFilter.SHOW_TEXT);
  const nodes: Text[] = rootNode.nodeType === Node.TEXT_NODE ? [rootNode as Text] : [];
  for (let n = walker.nextNode(); n; n = walker.nextNode()) nodes.push(n as Text);
  for (const node of nodes) {
    if (!range.intersectsNode(node) || node.parentElement?.closest(".katex-mathml")) continue;
    const part = document.createRange();
    part.selectNodeContents(node);
    if (node === range.startContainer) part.setStart(node, range.startOffset);
    if (node === range.endContainer) part.setEnd(node, range.endOffset);
    for (const r of Array.from(part.getClientRects())) {
      if (r.width > 0 && r.height > 0) rects.push(new DOMRect(r.left + window.scrollX, r.top + window.scrollY, r.width, r.height));
    }
  }
  return rects;
}

/**
 * The boxes sit on top of the text, so a blend mode keeps the text its own
 * color, as when Chromium paints the selection under it. Over Obsidian's
 * white page, multiply gives the same color as normal compositing; over the
 * dark page, screen is within about 10/255 of it.
 */
function blendMode(): string {
  return document.documentElement.dataset["theme"] === "dark" ? "screen" : "multiply";
}

function paintHighlight(range: Range): void {
  const layer = document.createElement("div");
  layer.id = HIGHLIGHT_LAYER_ID;
  layer.style.cssText = `position:absolute;left:0;top:0;width:0;height:0;pointer-events:none;mix-blend-mode:${blendMode()};`;
  for (const r of textRects(range)) {
    const box = document.createElement("div");
    box.style.cssText = `position:absolute;left:${r.left}px;top:${r.top}px;width:${r.width}px;height:${r.height}px;background:var(--text-selection);`;
    layer.appendChild(box);
  }
  document.body.appendChild(layer);
}

/**
 * The text of `selection` as it reads on the page. KaTeX writes every formula
 * twice, as visible HTML and as visually hidden MathML for screen readers, and
 * `Selection.toString()` includes both. The MathML is taken out of layout
 * while the text is read, so each formula is copied once.
 */
export function selectedText(selection: Selection, container: HTMLElement): string {
  if (selection.rangeCount === 0 || selection.isCollapsed) return "";
  const hidden: HTMLElement[] = [];
  for (const el of Array.from(container.querySelectorAll<HTMLElement>(".katex-mathml"))) {
    if (selection.containsNode(el, true)) {
      el.style.display = "none";
      hidden.push(el);
    }
  }
  try {
    return selection.toString();
  } finally {
    for (const el of hidden) el.style.removeProperty("display");
  }
}

export function clearSelection(): void {
  current = null;
  window.getSelection()?.removeAllRanges();
  document.getElementById(HIGHLIGHT_LAYER_ID)?.remove();
}
