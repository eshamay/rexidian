import type MarkdownIt from "markdown-it";
import type { Token } from "markdown-it";

/**
 * `#tag` and `#nested/tag` become `a.tag` pills. A tag needs at least one
 * non-numeric character, must follow whitespace (or an opening bracket), and
 * is never produced inside code (inline code and fences are consumed by
 * earlier rules) or headings (`# Heading` has a space after the hash).
 */

const TAG_CHAR = /[\p{L}\p{N}\p{M}_\-/]/u;
const HAS_NON_NUMERIC = /[^\p{N}/]/u;

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

export function tagsPlugin(md: MarkdownIt): void {
  md.inline.ruler.push("obsidian_tag", (state, silent) => {
    const src = state.src;
    const start = state.pos;
    if (src.charCodeAt(start) !== 0x23) return false;
    if (start > 0) {
      const before = src[start - 1] ?? "";
      if (!/[\s(]/.test(before)) return false;
    }
    let end = start + 1;
    while (end < src.length && TAG_CHAR.test(src[end] ?? "")) end++;
    // Surrogate pairs: \p{L} on a single UTF-16 unit misses astral letters; keep simple.
    const name = src.slice(start + 1, end).replace(/[/-]+$/, "");
    if (name === "" || !HAS_NON_NUMERIC.test(name)) return false;
    if (!silent) {
      const t: Token = state.push("obsidian_tag", "a", 0);
      t.content = name;
    }
    state.pos = start + 1 + name.length;
    return true;
  });

  md.renderer.rules["obsidian_tag"] = (tokens, idx) => {
    const name = esc((tokens[idx] as Token).content);
    return `<a href="#${name}" class="tag" target="_blank" rel="noopener nofollow">#${name}</a>`;
  };
}
