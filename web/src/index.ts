import { renderNote } from "./markdown/render";
import { enhance } from "./markdown/enhance";
import { type HeadingInfo, listHeadings } from "./outline";
import { clearSearch, search, type SearchResult, step } from "./search";
import { caretAt, clearSelection, extendTo, selectBetween, selectBlockAt, selectWordAt } from "./selection";

/**
 * Bridge API the Swift host calls through `evaluateJavaScript`.
 *
 * The page knows nothing about Rex. Swift sends text and settings and reads
 * layout back. Layout can change after `render` returns (images, fonts,
 * KaTeX, mermaid; spike S2), so the page posts `layout` messages to the
 * `rexidian` script message handler whenever the document height changes,
 * and one `settled` message once everything that was loading has finished.
 */
export type Theme = "light" | "dark";

export interface RenderRequest {
  theme: Theme;
  /** Directory URL of the note (ending in "/"), so relative images and links resolve. */
  baseHref?: string;
  /** Note names (without extension) that exist, for unresolved-link styling. Omit to treat all as resolved. */
  notes?: string[];
  /** Show the file name as Obsidian's inline title. */
  inlineTitle?: string;
}

export interface RenderResult {
  /** Document height in CSS pixels right after layout. */
  height: number;
  /** Width the page laid out at, in CSS pixels. */
  width: number;
  /** Increases with every render; layout messages carry it so the host can drop stale ones. */
  generation: number;
}

export interface LayoutMessage {
  type: "layout" | "settled";
  height: number;
  generation: number;
}

export interface ClickResult {
  /** "fold" when a collapsible callout was toggled, "link" for a link, else "other" or "none". */
  target: "fold" | "link" | "other" | "none";
  href?: string;
  /** True for Obsidian internal links (wikilinks), whose href is a note name, not a URL. */
  internal?: boolean;
}

export interface RexidianBridge {
  render(source: string, request: RenderRequest): RenderResult;
  /** Current document height in CSS pixels. */
  height(): number;
  /** Click at document coordinates (CSS px from the top-left of the page). */
  click(x: number, y: number): ClickResult;
  /** Document y (CSS px) of the heading whose text matches `fragment`, or -1. */
  anchor(fragment: string): number;
  /**
   * Selects the text between two document points (a drag from x0,y0 to
   * x1,y1, in CSS px) and returns it. The page paints the selection, so the
   * host re-takes its tiles afterward.
   */
  select(x0: number, y0: number, x1: number, y1: number): string;
  /** Selects the word at a document point (double click or tap) and returns it. */
  selectWord(x: number, y: number): string;
  /** Selects the paragraph at a document point (triple click or tap) and returns it. */
  selectBlock(x: number, y: number): string;
  /** Moves the nearer end of the selection to a document point and returns the new text ("" with no selection). */
  extendSelection(x: number, y: number): string;
  /** Removes the selection. */
  clearSelection(): void;
  /** The note's headings in order, for the outline. Headings hidden in folded callouts are left out. */
  headings(): HeadingInfo[];
  /**
   * Highlights every match of `query` (ignoring case) and makes current the
   * first one at or below document y `fromY` (CSS px).
   */
  search(query: string, fromY: number): SearchResult;
  /** Moves the current match by `delta`, wrapping around. */
  searchStep(delta: number): SearchResult;
  clearSearch(): void;
}

interface WebKitWindow {
  webkit?: { messageHandlers?: { rexidian?: { postMessage(message: LayoutMessage): void } } };
}

let generation = 0;
let lastPostedHeight = -1;
let observer: ResizeObserver | undefined;

const root = (): HTMLElement => {
  const el = document.getElementById("rexidian-root");
  if (!el) throw new Error("rexidian: #rexidian-root missing from page");
  return el;
};

/**
 * Height of the note's content in CSS pixels. The host sets a min-height on
 * <html> (rounded up to whole terminal rows) so snapshots never run past the
 * end of the document; measuring the root element keeps that from feeding
 * back into the reported height.
 */
const documentHeight = (): number => Math.ceil(root().getBoundingClientRect().height);

function post(type: LayoutMessage["type"], gen: number): void {
  if (gen !== generation) return;
  const height = documentHeight();
  if (type === "layout") {
    if (height === lastPostedHeight) return;
    lastPostedHeight = height;
  }
  (window as unknown as WebKitWindow).webkit?.messageHandlers?.rexidian?.postMessage({ type, height, generation: gen });
}

function setBase(href: string | undefined): void {
  let base = document.querySelector("base");
  if (!href) {
    base?.remove();
    return;
  }
  if (!base) {
    base = document.createElement("base");
    document.head.prepend(base);
  }
  base.href = href;
}

/** Resolves when every image has loaded or failed, or after `timeoutMs`. */
function imagesSettled(el: HTMLElement, timeoutMs: number): Promise<void> {
  const images = Array.from(el.querySelectorAll("img"));
  // Already failed before we got here (complete, but no pixels).
  for (const img of images) if (img.complete && img.naturalWidth === 0) replaceBrokenImage(img);
  const pending = images
    .filter((img) => !img.complete)
    .map((img) => new Promise<void>((resolve) => {
      img.addEventListener("load", () => resolve(), { once: true });
      img.addEventListener("error", () => { replaceBrokenImage(img); resolve(); }, { once: true });
    }));
  const timeout = new Promise<void>((resolve) => setTimeout(resolve, timeoutMs));
  return Promise.race([Promise.all(pending).then(() => undefined), timeout]);
}

const bridge: RexidianBridge = {
  render(source, request) {
    const gen = ++generation;
    lastPostedHeight = -1;
    clearSelection();  // the highlight belongs to the page being replaced
    clearSearch();
    document.documentElement.dataset.theme = request.theme;
    setBase(request.baseHref);
    const known = request.notes ? new Set(request.notes.map((n) => n.toLowerCase())) : undefined;
    const options: Parameters<typeof renderNote>[1] = {};
    if (known) options.resolveLink = (target: string) => known.has(target.toLowerCase());
    if (request.inlineTitle) options.inlineTitle = request.inlineTitle;

    const el = root();
    el.innerHTML = renderNote(source, options);

    observer?.disconnect();
    // setTimeout, not requestAnimationFrame: a WKWebView with no window never
    // runs animation frames, so rAF callbacks would never fire.
    observer = new ResizeObserver(() => setTimeout(() => post("layout", gen), 0));
    observer.observe(el);

    void Promise.all([
      enhance(el),
      imagesSettled(el, 3000),
      document.fonts ? document.fonts.ready.then(() => undefined) : Promise.resolve(),
    ]).then(() => setTimeout(() => post("settled", gen), 0));

    lastPostedHeight = documentHeight();
    return { height: lastPostedHeight, width: document.documentElement.clientWidth, generation: gen };
  },
  height: documentHeight,
  click(x, y) {
    // elementFromPoint works in viewport coordinates, so bring the point into view.
    window.scrollTo(0, Math.max(0, y - 40));
    const el = document.elementFromPoint(x, y - window.scrollY);
    if (!(el instanceof HTMLElement || el instanceof SVGElement)) return { target: "none" };
    const link = el.closest("a");
    if (link) {
      return {
        target: "link",
        href: link.getAttribute("data-href") ?? link.getAttribute("href") ?? "",
        internal: link.classList.contains("internal-link"),
      };
    }
    const title = el.closest(".callout-title");
    const foldable = title?.closest(".callout")?.classList.contains("is-collapsible") ?? false;
    // A real click event, so enhance()'s handlers (callout folding) run.
    el.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, clientX: x, clientY: y - window.scrollY }));
    return { target: foldable ? "fold" : "other" };
  },
  anchor(fragment) {
    const want = normalizeHeading(fragment);
    for (const h of Array.from(root().querySelectorAll<HTMLElement>("h1, h2, h3, h4, h5, h6"))) {
      if (h.classList.contains("inline-title")) continue;
      if (normalizeHeading(h.textContent ?? "") === want) {
        return Math.max(0, Math.floor(h.getBoundingClientRect().top + window.scrollY));
      }
    }
    return -1;
  },
  select(x0, y0, x1, y1) {
    const el = root();
    const anchor = caretAt(el, x0, y0);
    const focus = caretAt(el, x1, y1);
    return selectBetween(el, anchor, focus);
  },
  selectWord(x, y) {
    const el = root();
    return selectWordAt(el, caretAt(el, x, y));
  },
  selectBlock(x, y) {
    const el = root();
    return selectBlockAt(el, caretAt(el, x, y));
  },
  extendSelection(x, y) {
    const el = root();
    return extendTo(el, caretAt(el, x, y));
  },
  clearSelection,
  search(query, fromY) {
    return search(root(), query, fromY);
  },
  searchStep: step,
  clearSearch,
  headings() {
    return listHeadings(root());
  },
};

/** Obsidian matches heading links on the heading text, ignoring case and extra spaces. */
function normalizeHeading(s: string): string {
  return s.replace(/\s+/g, " ").trim().toLowerCase();
}

/**
 * A local image that fails to load shows as Obsidian's unresolved embed (the
 * file name as a dimmed internal link) instead of WebKit's broken-image box.
 */
function replaceBrokenImage(img: HTMLImageElement): void {
  if (!img.src.startsWith("file:")) return;
  const name = decodeURIComponent((img.getAttribute("src") ?? "").split("/").pop() ?? "");
  const link = document.createElement("a");
  link.className = "internal-link is-unresolved";
  link.setAttribute("data-href", name);
  link.textContent = name;
  const embed = img.closest(".internal-embed") ?? img;
  embed.replaceWith(link);
}

declare global {
  interface Window {
    rexidian: RexidianBridge;
  }
}

window.rexidian = bridge;
