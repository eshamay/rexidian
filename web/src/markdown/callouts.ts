import type MarkdownIt from "markdown-it";
import type { Token } from "markdown-it";
import { icon } from "./icons";

/**
 * Obsidian callouts: `> [!type] Title`, `> [!type]-` (collapsed),
 * `> [!type]+` (expanded). Markup mirrors Obsidian's DOM:
 *
 *   div.callout[data-callout] > div.callout-title (div.callout-icon,
 *   div.callout-title-inner, div.callout-fold) + div.callout-content
 */

/** Alias to Lucide icon name, from the Obsidian 1.12.7 stylesheet. */
const ICONS: Record<string, string> = {
  note: "pencil",
  abstract: "clipboard-list",
  summary: "clipboard-list",
  tldr: "clipboard-list",
  info: "info",
  todo: "check-circle-2",
  important: "flame",
  tip: "flame",
  hint: "flame",
  success: "check",
  check: "check",
  done: "check",
  question: "help-circle",
  help: "help-circle",
  faq: "help-circle",
  warning: "alert-triangle",
  caution: "alert-triangle",
  attention: "alert-triangle",
  failure: "x",
  fail: "x",
  missing: "x",
  danger: "zap",
  error: "zap",
  bug: "bug",
  example: "list",
  quote: "quote",
  cite: "quote",
};

const HEAD = /^\[!([^\]\s]+)\]([+-])?[ \t]*/;

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

function capitalize(type: string): string {
  return type.charAt(0).toUpperCase() + type.slice(1);
}

function raw(state: { Token: new (type: string, tag: string, nesting: 0 | 1 | -1) => Token }, html: string): Token {
  const t = new state.Token("html_block", "", 0);
  t.content = html;
  t.block = true;
  return t;
}

export function calloutsPlugin(md: MarkdownIt): void {
  md.core.ruler.push("obsidian_callouts", (state) => {
    const tokens = state.tokens;
    for (let i = 0; i < tokens.length; i++) {
      const open = tokens[i];
      if (!open || open.type !== "blockquote_open") continue;
      const pOpen = tokens[i + 1];
      const inline = tokens[i + 2];
      if (!pOpen || pOpen.type !== "paragraph_open" || !inline || inline.type !== "inline") continue;
      const firstLine = inline.content.split("\n", 1)[0] ?? "";
      const head = HEAD.exec(firstLine);
      if (!head || !head[1]) continue;
      const rawType = head[1];
      const type = rawType.toLowerCase();
      const fold = head[2] ?? "";

      // Find the matching blockquote_close (same level).
      let close = -1;
      for (let j = i + 3; j < tokens.length; j++) {
        const t = tokens[j];
        if (t && t.type === "blockquote_close" && t.level === open.level) {
          close = j;
          break;
        }
      }
      if (close < 0) continue;

      // Split the first paragraph's inline children at the first line break.
      const children = inline.children ?? [];
      let brk = children.findIndex((c) => c.type === "softbreak" || c.type === "hardbreak");
      if (brk < 0) brk = children.length;
      const titleChildren = children.slice(0, brk);
      const restChildren = children.slice(brk + 1);
      const first = titleChildren[0];
      if (first && first.type === "text") {
        first.content = first.content.replace(HEAD, "");
        if (first.content === "") titleChildren.shift();
      }

      const titleToken = new state.Token("inline", "", 0);
      titleToken.children = titleChildren;
      titleToken.content = titleChildren.length ? firstLine.replace(HEAD, "") : "";
      titleToken.level = open.level + 1;

      const iconName = ICONS[type] ?? "pencil";
      const classes = ["callout"];
      if (fold) classes.push("is-collapsible");
      if (fold === "-") classes.push("is-collapsed");
      const attrs =
        `class="${classes.join(" ")}" data-callout="${esc(type)}"` +
        (fold ? ` data-callout-fold="${fold}"` : "");
      const defaultTitle = titleChildren.length === 0;
      const headHtml =
        `<div ${attrs}><div class="callout-title"><div class="callout-icon">${icon(iconName)}</div>` +
        `<div class="callout-title-inner">${defaultTitle ? esc(capitalize(type)) : ""}`;
      const tailHtml =
        `</div>${fold ? `<div class="callout-fold">${icon("chevron-down")}</div>` : ""}</div>` +
        `<div class="callout-content">`;

      const replacement: Token[] = [raw(state, headHtml)];
      if (!defaultTitle) replacement.push(titleToken);
      replacement.push(raw(state, tailHtml));

      // Keep the rest of the first paragraph (after the title line) as content.
      const pClose = tokens[i + 3];
      if (restChildren.length > 0) {
        inline.children = restChildren;
        inline.content = inline.content.split("\n").slice(1).join("\n");
        replacement.push(pOpen, inline);
        if (pClose) replacement.push(pClose);
      }
      // Drop: blockquote_open, paragraph_open, inline, paragraph_close (i..i+3).
      // The original paragraph_close sits at i+3 when the paragraph is a single block.
      tokens.splice(i, 4, ...replacement);

      // Recompute the close index after the splice and swap it for closing divs.
      const delta = replacement.length - 4;
      const closeTok = tokens[close + delta];
      if (closeTok && closeTok.type === "blockquote_close") {
        tokens[close + delta] = raw(state, "</div></div>\n");
      }
      // Re-scan from the callout body so nested callouts are handled.
    }
    return true;
  });
}
