import type { MarkdownIt } from "markdown-it";
import "./prism-pre";
import Prism from "prismjs";
// Core already registers markup (html/xml/svg), css, clike and javascript.
// Order matters: a component must come after the ones it extends.
import "prismjs/components/prism-bash";
import "prismjs/components/prism-c";
import "prismjs/components/prism-cpp";
import "prismjs/components/prism-csharp";
import "prismjs/components/prism-diff";
import "prismjs/components/prism-docker";
import "prismjs/components/prism-go";
import "prismjs/components/prism-java";
import "prismjs/components/prism-json";
import "prismjs/components/prism-kotlin";
import "prismjs/components/prism-lua";
import "prismjs/components/prism-markdown";
import "prismjs/components/prism-python";
import "prismjs/components/prism-ruby";
import "prismjs/components/prism-rust";
import "prismjs/components/prism-sql";
import "prismjs/components/prism-swift";
import "prismjs/components/prism-toml";
import "prismjs/components/prism-typescript";
import "prismjs/components/prism-yaml";

/**
 * Fenced code with Prism token classes (`token keyword`, ...), the same
 * classes Obsidian's Reading view uses, so the `.token.*` rules in the
 * stylesheet apply. Synchronous and DOM-free.
 */

const ALIASES: Record<string, string> = {
  zsh: "bash",
  console: "bash",
  jsonc: "json",
  json5: "json",
  dockerfile: "docker",
  "c++": "cpp",
  "c#": "csharp",
  cs: "csharp",
  golang: "go",
  kt: "kotlin",
  tsx: "typescript",
  jsx: "javascript",
  mjs: "javascript",
  cjs: "javascript",
  htm: "markup",
  plist: "markup",
};

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

/** Highlighted inner HTML for `code`, or null when the language is unknown. */
export function highlight(code: string, lang: string): string | null {
  const key = ALIASES[lang] ?? lang;
  const grammar = Prism.languages[key];
  if (!grammar) return null;
  return Prism.highlight(code, grammar, key);
}

export function fencePlugin(md: MarkdownIt): void {
  md.renderer.rules.fence = (tokens, idx) => {
    const token = tokens[idx];
    if (!token) return "";
    const lang = (token.info.trim().split(/\s+/, 1)[0] ?? "").toLowerCase();
    if (lang === "mermaid") {
      // Placeholder; enhance() swaps the source for an SVG.
      return `<div class="mermaid" data-mermaid-state="pending">${esc(token.content)}</div>\n`;
    }
    const html = lang ? highlight(token.content, lang) : null;
    const body = html ?? esc(token.content);
    const cls = lang ? ` class="language-${esc(lang)}"` : "";
    return `<pre${cls}><code${cls}>${body}</code></pre>\n`;
  };
}
