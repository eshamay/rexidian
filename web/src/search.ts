import { textRects } from "./selection";

/**
 * In-page search, drawn the way Obsidian 1.15.1 draws it (app.css,
 * `.search-highlight > div`): each match gets a box with a 2px ring in
 * `--text-normal` at 30% opacity, blended with darken (light) or lighten
 * (dark); the current match gets a 3px ring in `--text-accent`, fully opaque.
 * There is no fill. See docs/architecture.md § Styling.
 */

export interface SearchResult {
  /** Visible matches found. */
  count: number;
  /** Index of the current match, or -1. */
  active: number;
  /** Document y (CSS px) of the current match's top, or -1. */
  y: number;
}

export const SEARCH_LAYER_ID = "rexidian-search";
const MAX_MATCHES = 1000;
/** Elements whose text never runs into a neighbor's in a match. */
const BLOCKS = "p, li, h1, h2, h3, h4, h5, h6, td, th, pre, blockquote, dt, dd, figcaption, div";

let matches: Range[] = [];
let active = -1;

/** Lowercase that keeps string length, so offsets still line up with the text node. */
function fold(s: string): string {
  const lower = s.toLowerCase();
  return lower.length === s.length ? lower : s;
}

/** Text nodes of `container` that can match, in document order, joined into one searchable string. */
function collect(container: HTMLElement): { text: string; spans: { node: Text; start: number }[] } {
  const spans: { node: Text; start: number }[] = [];
  let text = "";
  let lastBlock: Element | null = null;
  const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
  for (let n = walker.nextNode(); n; n = walker.nextNode()) {
    const node = n as Text;
    const parent = node.parentElement;
    if (!parent || parent.closest(".katex-mathml, script, style")) continue;
    const block = parent.closest(BLOCKS);
    // A break between blocks, so "end." in one paragraph and "Start" in the next never match together.
    if (lastBlock && block !== lastBlock) text += "\u0000";
    lastBlock = block;
    spans.push({ node, start: text.length });
    text += fold(node.data);
  }
  return { text, spans };
}

/** The text node and offset at position `pos` of the joined string. */
function locate(spans: { node: Text; start: number }[], pos: number, end: boolean): { node: Text; offset: number } {
  let lo = 0;
  let hi = spans.length - 1;
  while (lo < hi) {
    const mid = (lo + hi + 1) >> 1;
    const s = spans[mid];
    if (s && (s.start < pos || (!end && s.start === pos))) lo = mid;
    else hi = mid - 1;
  }
  const span = spans[lo] ?? spans[0];
  if (!span) throw new Error("rexidian: no text to search");
  return { node: span.node, offset: Math.min(pos - span.start, span.node.length) };
}

function topOf(range: Range): number {
  const r = textRects(range)[0];
  return r ? r.top : -1;
}

function result(): SearchResult {
  const range = matches[active];
  return { count: matches.length, active, y: range ? Math.max(0, Math.floor(topOf(range))) : -1 };
}

/**
 * Finds `query` (ignoring case) in the note, highlights every visible match,
 * and makes current the first match at or below document y `fromY`.
 */
export function search(container: HTMLElement, query: string, fromY: number): SearchResult {
  clearSearch();
  const needle = fold(query);
  if (!needle) return result();
  const { text, spans } = collect(container);
  for (let at = text.indexOf(needle); at >= 0 && matches.length < MAX_MATCHES; at = text.indexOf(needle, at + needle.length)) {
    const start = locate(spans, at, false);
    const end = locate(spans, at + needle.length, true);
    const range = document.createRange();
    range.setStart(start.node, start.offset);
    range.setEnd(end.node, end.offset);
    // Matches with no boxes are hidden (inside a folded callout); n and N must not land on them.
    if (textRects(range).length > 0) matches.push(range);
  }
  if (matches.length > 0) {
    const below = matches.findIndex((r) => topOf(r) >= fromY);
    active = below >= 0 ? below : 0;
  }
  paint();
  return result();
}

/** Moves the current match by `delta` (wrapping) and returns the new state. */
export function step(delta: number): SearchResult {
  if (matches.length === 0) return result();
  active = (((active + delta) % matches.length) + matches.length) % matches.length;
  paint();
  return result();
}

export function clearSearch(): void {
  matches = [];
  active = -1;
  document.getElementById(SEARCH_LAYER_ID)?.remove();
}

function paint(): void {
  document.getElementById(SEARCH_LAYER_ID)?.remove();
  if (matches.length === 0) return;
  const blend = document.documentElement.dataset["theme"] === "dark" ? "lighten" : "darken";
  const layer = document.createElement("div");
  layer.id = SEARCH_LAYER_ID;
  layer.style.cssText = "position:absolute;left:0;top:0;width:0;height:0;pointer-events:none;";
  matches.forEach((range, i) => {
    const current = i === active;
    for (const r of textRects(range)) {
      const box = document.createElement("div");
      box.className = current ? "is-active" : "";
      box.style.cssText =
        `position:absolute;left:${r.left}px;top:${r.top}px;width:${r.width}px;height:${r.height}px;border-radius:2px;` +
        (current
          ? "box-shadow:0 0 0 3px var(--text-accent);opacity:1;"
          : `box-shadow:0 0 0 2px var(--text-normal);opacity:.3;mix-blend-mode:${blend};`);
      layer.appendChild(box);
    }
  });
  document.body.appendChild(layer);
}
