import type { MarkdownIt, Token } from "markdown-it";
import type { RenderEnv } from "./env";

/**
 * Wikilinks and embeds.
 *
 *   [[Note]]  [[Note|alias]]  [[Note#Heading]]  [[Note#^block]]  [[#Heading]]
 *   ![[Note]] (placeholder)  ![[img.png|300x200]]  ![alt|300](path)
 *
 * Embedded notes render as a placeholder naming the note; real transclusion
 * is a later milestone. Image src stays relative to the note (the host sets
 * a base URL).
 */

const IMAGE_EXT = new Set(["png", "jpg", "jpeg", "gif", "svg", "webp", "bmp", "avif", "ico"]);
const AUDIO_EXT = new Set(["mp3", "wav", "m4a", "ogg", "3gp", "flac", "aac"]);
const VIDEO_EXT = new Set(["mp4", "webm", "ogv", "mov", "mkv"]);
const SIZE = /^(\d+)(?:x(\d+))?$/;

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

interface Parsed {
  /** Everything before `#`, extension stripped for `.md`. */
  note: string;
  /** Text after the first `#`, or "". */
  sub: string;
  /** Full target as written (`.md` stripped), used for href. */
  target: string;
  /** Text after the first `|`, or null. */
  alias: string | null;
  /** Length consumed in the source, including brackets. */
  length: number;
}

function parseBracket(src: string, pos: number): Parsed | null {
  if (!src.startsWith("[[", pos)) return null;
  const end = src.indexOf("]]", pos + 2);
  if (end < 0) return null;
  const inner = src.slice(pos + 2, end).replace(/\\\|/g, "|");
  if (inner.trim() === "" || /[\n[\]]/.test(inner)) return null;
  const bar = inner.indexOf("|");
  const targetRaw = (bar < 0 ? inner : inner.slice(0, bar)).trim();
  const alias = bar < 0 ? null : inner.slice(bar + 1).trim();
  const hash = targetRaw.indexOf("#");
  const noteRaw = hash < 0 ? targetRaw : targetRaw.slice(0, hash);
  const sub = hash < 0 ? "" : targetRaw.slice(hash + 1);
  const note = noteRaw.replace(/\.md$/i, "");
  return { note, sub, target: note + (hash < 0 ? "" : "#" + sub), alias, length: end + 2 - pos };
}

function extOf(note: string): string {
  const m = /\.([A-Za-z0-9]+)$/.exec(note);
  return m && m[1] ? m[1].toLowerCase() : "";
}

function displayFor(p: Parsed): string {
  if (p.alias) return p.alias;
  const name = p.note.split("/").pop() ?? p.note;
  if (!p.sub) return name;
  // Obsidian shows "Note > Heading"; nested headings use " > " too.
  const sub = p.sub.split("#").join(" > ");
  return name ? `${name} > ${sub}` : sub;
}

export function wikilinksPlugin(md: MarkdownIt): void {
  // [[...]] links
  md.inline.ruler.before("link", "wikilink", (state, silent) => {
    if (state.src.charCodeAt(state.pos) !== 0x5b) return false;
    const p = parseBracket(state.src, state.pos);
    if (!p) return false;
    if (!silent) {
      const t = state.push("wikilink", "a", 0);
      t.content = displayFor(p);
      const env = state.env as RenderEnv | undefined;
      const resolved = p.note === "" ? true : env?.resolveLink ? env.resolveLink(p.note) : true;
      t.meta = { target: p.target, resolved };
    }
    state.pos += p.length;
    return true;
  });

  md.renderer.rules["wikilink"] = (tokens, idx) => {
    const t = tokens[idx] as Token;
    const meta = t.meta as { target: string; resolved: boolean };
    const href = esc(meta.target);
    const cls = meta.resolved ? "internal-link" : "internal-link is-unresolved";
    return `<a class="${cls}" data-href="${href}" href="${href}">${esc(t.content)}</a>`;
  };

  // ![[...]] embeds
  md.inline.ruler.before("image", "wikiembed", (state, silent) => {
    if (state.src.charCodeAt(state.pos) !== 0x21 || state.src.charCodeAt(state.pos + 1) !== 0x5b) return false;
    const p = parseBracket(state.src, state.pos + 1);
    if (!p) return false;
    if (!silent) {
      const ext = extOf(p.note);
      const parts = p.alias === null ? [] : p.alias.split("|");
      const last = parts[parts.length - 1];
      const size = last !== undefined ? SIZE.exec(last.trim()) : null;
      if (size) parts.pop();
      const alt = parts.join("|").trim();
      if (IMAGE_EXT.has(ext)) {
        const t = state.push("embed_image", "img", 0);
        t.attrSet("src", encodeURI(p.note));
        t.attrSet("alt", alt || p.note.split("/").pop() || p.note);
        if (size && size[1]) t.attrSet("width", size[1]);
        if (size && size[2]) t.attrSet("height", size[2]);
        t.meta = { target: p.target };
      } else if (AUDIO_EXT.has(ext) || VIDEO_EXT.has(ext)) {
        const t = state.push("embed_media", "", 0);
        t.meta = { kind: AUDIO_EXT.has(ext) ? "audio" : "video", src: encodeURI(p.note) };
      } else {
        const t = state.push("embed_note", "", 0);
        t.meta = { name: p.target, display: p.target || p.note, block: false };
      }
    }
    state.pos += p.length + 1;
    return true;
  });

  md.renderer.rules["embed_image"] = (tokens, idx, _o, _e, self) => {
    const t = tokens[idx] as Token;
    const meta = t.meta as { target: string };
    return `<span class="internal-embed image-embed" src="${esc(meta.target)}"><img${self.renderAttrs(t)}></span>`;
  };

  md.renderer.rules["embed_media"] = (tokens, idx) => {
    const m = (tokens[idx] as Token).meta as { kind: "audio" | "video"; src: string };
    return `<${m.kind} class="internal-embed" controls src="${esc(m.src)}"></${m.kind}>`;
  };

  md.renderer.rules["embed_note"] = (tokens, idx) => {
    const m = (tokens[idx] as Token).meta as { name: string; display: string; block: boolean };
    const name = esc(m.display);
    const body =
      `<div class="markdown-embed-title">${name}</div>` + `<div class="markdown-embed-content"></div>`;
    const tag = m.block ? "div" : "span";
    return `<${tag} class="internal-embed markdown-embed" src="${esc(m.name)}" alt="${name}">${body}</${tag}>`;
  };

  md.core.ruler.push("obsidian_embeds", (state) => {
    const tokens = state.tokens;
    for (let i = 0; i < tokens.length; i++) {
      const t = tokens[i];
      if (!t || t.type !== "inline" || !t.children) continue;

      // A paragraph holding only a note embed becomes a block-level embed.
      const only = t.children.length === 1 ? t.children[0] : undefined;
      const prev = tokens[i - 1];
      const next = tokens[i + 1];
      if (
        only &&
        only.type === "embed_note" &&
        prev?.type === "paragraph_open" &&
        next?.type === "paragraph_close"
      ) {
        (only.meta as { block: boolean }).block = true;
        prev.hidden = true;
        next.hidden = true;
      }

      // ![alt|300](path) width syntax.
      for (const child of t.children) {
        if (child.type !== "image") continue;
        const m = /^(.*?)\|(\d+)(?:x(\d+))?$/s.exec(child.content);
        if (!m) continue;
        const alt = (m[1] ?? "").trim();
        if (m[2]) child.attrSet("width", m[2]);
        if (m[3]) child.attrSet("height", m[3]);
        child.content = alt;
        const text = new state.Token("text", "", 0);
        text.content = alt;
        child.children = [text];
      }
    }
    return true;
  });
}
