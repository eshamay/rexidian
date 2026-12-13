import type MarkdownIt from "markdown-it";
import type { Token } from "markdown-it";

/**
 * Raw HTML is allowed (Obsidian renders it) but cannot run script:
 * `<script>` elements, `on*` event attributes, `srcdoc`, and `javascript:`
 * URLs are removed from raw HTML tokens. Markdown-generated markup is not
 * touched.
 */

const SCRIPT_BLOCK = /<script\b[\s\S]*?(?:<\/script\s*>|$)/gi;
const SCRIPT_TAG = /<\/?script\b[^>]*>?/gi;
const TAG = /<[a-zA-Z][^\s/>]*(?:"[^"]*"|'[^']*'|[^'">])*>/g;
const ATTR = /\s+([^\s"'<>/=]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/g;

function cleanTag(tag: string): string {
  const nameEnd = tag.search(/[\s/>]/);
  const name = tag.slice(0, nameEnd < 0 ? tag.length : nameEnd);
  const selfClose = /\/\s*>$/.test(tag) ? " /" : "";
  const inside = tag.slice(name.length).replace(/\/?\s*>$/, "");
  const kept: string[] = [];
  for (const m of inside.matchAll(ATTR)) {
    const attr = (m[1] ?? "").toLowerCase();
    const value = m[2] ?? m[3] ?? m[4] ?? "";
    if (attr.startsWith("on") || attr === "srcdoc") continue;
    if (/^(href|src|xlink:href|action|formaction|data)$/.test(attr) && /^[\s\u0000-\u001f]*(javascript|vbscript):/i.test(decodeEntities(value))) continue;
    kept.push(m[0]);
  }
  return `${name}${kept.join("")}${selfClose}>`;
}

function decodeEntities(s: string): string {
  return s
    .replace(/&#x([0-9a-f]+);?/gi, (_, h: string) => String.fromCodePoint(parseInt(h, 16)))
    .replace(/&#(\d+);?/g, (_, d: string) => String.fromCodePoint(parseInt(d, 10)))
    .replace(/&colon;/gi, ":")
    .replace(/&Tab;|&NewLine;/gi, "");
}

export function sanitizeHtml(html: string): string {
  return html.replace(SCRIPT_BLOCK, "").replace(SCRIPT_TAG, "").replace(TAG, cleanTag);
}

export function linksPlugin(md: MarkdownIt): void {
  // Sanitize raw HTML first; the rules registered after this one only add trusted markup.
  md.core.ruler.push("rexidian_sanitize", (state) => {
    for (const t of state.tokens) {
      if (t.type === "html_block") t.content = sanitizeHtml(t.content);
      else if (t.type === "inline" && t.children) {
        for (const c of t.children) if (c.type === "html_inline") c.content = sanitizeHtml(c.content);
      }
    }
    return true;
  });

  // Block-level raw HTML must not carry markdown-it's own link validation bypass:
  // markdown links are already filtered by validateLink (no javascript:).
  md.core.ruler.push("rexidian_external_links", (state) => {
    for (const t of state.tokens) {
      if (t.type !== "inline" || !t.children) continue;
      for (const c of t.children as Token[]) {
        if (c.type !== "link_open") continue;
        const href = c.attrGet("href") ?? "";
        if (/^https?:\/\//i.test(href)) {
          c.attrJoin("class", "external-link");
          c.attrSet("target", "_blank");
          c.attrSet("rel", "noopener nofollow");
        }
      }
    }
    return true;
  });
}
