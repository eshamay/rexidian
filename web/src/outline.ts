export interface HeadingInfo {
  level: number;
  text: string;
  /** Document y (CSS px) of the heading's top. */
  y: number;
}

/**
 * Headings under `el` with their level, text, and document y, for the
 * outline. Leaves out the inline title, empty headings, and headings with no
 * boxes (inside a folded callout).
 */
export function listHeadings(el: HTMLElement): HeadingInfo[] {
  const out: HeadingInfo[] = [];
  for (const h of Array.from(el.querySelectorAll<HTMLElement>("h1, h2, h3, h4, h5, h6"))) {
    if (h.classList.contains("inline-title") || h.getClientRects().length === 0) continue;
    const text = (h.textContent ?? "").replace(/\s+/g, " ").trim();
    if (!text) continue;
    out.push({ level: Number(h.tagName[1]), text, y: Math.max(0, Math.floor(h.getBoundingClientRect().top + window.scrollY)) });
  }
  return out;
}
