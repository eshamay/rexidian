import type MarkdownIt from "markdown-it";
import type { Token } from "markdown-it";
import katex from "katex";

/**
 * `$inline$` and `$$block$$` math rendered with KaTeX.
 *
 * Obsidian's rules for inline math: the opening `$` must not be followed by
 * whitespace, the closing `$` must not be preceded by whitespace and must
 * not be followed by a digit. That keeps prices like "$5 and $10" literal.
 */

function render(tex: string, displayMode: boolean): string {
  try {
    return katex.renderToString(tex, { displayMode, throwOnError: false, strict: "ignore", output: "htmlAndMathml" });
  } catch {
    const esc = tex.replace(/&/g, "&amp;").replace(/</g, "&lt;");
    return `<span class="math-error">${esc}</span>`;
  }
}

export function mathPlugin(md: MarkdownIt): void {
  md.inline.ruler.before("escape", "math_inline", (state, silent) => {
    const src = state.src;
    const pos = state.pos;
    if (src.charCodeAt(pos) !== 0x24) return false;

    // $$ ... $$ inside a paragraph renders as display math.
    if (src.charCodeAt(pos + 1) === 0x24) {
      const close = src.indexOf("$$", pos + 2);
      if (close < 0 || close === pos + 2) return false;
      if (!silent) {
        const t = state.push("math_inline", "", 0);
        t.content = src.slice(pos + 2, close).trim();
        t.meta = { display: true };
      }
      state.pos = close + 2;
      return true;
    }

    const start = pos + 1;
    const first = src[start];
    if (first === undefined || /\s/.test(first)) return false;
    let j = start;
    while (j < src.length) {
      const c = src[j];
      if (c === "\\") {
        j += 2;
        continue;
      }
      if (c === "$") break;
      j++;
    }
    if (j >= src.length) return false;
    if (/\s/.test(src[j - 1] ?? "")) return false;
    if (/[0-9]/.test(src[j + 1] ?? "")) return false;
    if (!silent) {
      const t = state.push("math_inline", "", 0);
      t.content = src.slice(start, j);
      t.meta = { display: false };
    }
    state.pos = j + 1;
    return true;
  });

  md.block.ruler.before("fence", "math_block", (state, startLine, endLine, silent) => {
    let pos = (state.bMarks[startLine] ?? 0) + (state.tShift[startLine] ?? 0);
    let max = state.eMarks[startLine] ?? 0;
    if ((state.sCount[startLine] ?? 0) - state.blkIndent >= 4) return false;
    if (state.src.slice(pos, pos + 2) !== "$$") return false;

    const firstRest = state.src.slice(pos + 2, max);
    let content = "";
    let last = startLine;
    const sameLine = firstRest.indexOf("$$");
    if (sameLine >= 0) {
      if (firstRest.slice(sameLine + 2).trim() !== "") return false; // inline display math in a paragraph
      content = firstRest.slice(0, sameLine);
    } else {
      const parts: string[] = [firstRest];
      let found = false;
      for (let line = startLine + 1; line < endLine; line++) {
        pos = (state.bMarks[line] ?? 0) + (state.tShift[line] ?? 0);
        max = state.eMarks[line] ?? 0;
        const text = state.src.slice(pos, max);
        const idx = text.indexOf("$$");
        if (idx >= 0) {
          parts.push(text.slice(0, idx));
          last = line;
          found = true;
          break;
        }
        parts.push(text);
      }
      if (!found) return false;
      content = parts.join("\n");
    }
    if (silent) return true;
    const t: Token = state.push("math_block", "", 0);
    t.block = true;
    t.content = content.trim();
    t.map = [startLine, last + 1];
    state.line = last + 1;
    return true;
  });

  md.renderer.rules["math_inline"] = (tokens, idx) => {
    const t = tokens[idx] as Token;
    const display = (t.meta as { display: boolean }).display;
    return `<span class="math ${display ? "math-block" : "math-inline"}">${render(t.content, display)}</span>`;
  };
  md.renderer.rules["math_block"] = (tokens, idx) =>
    `<div class="math math-block">${render((tokens[idx] as Token).content, true)}</div>\n`;
}
