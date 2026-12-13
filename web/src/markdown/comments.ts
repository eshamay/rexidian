/**
 * Obsidian `%%comments%%` are removed from Reading view. Comments may be
 * inline or span several lines. Fenced code blocks and inline code spans are
 * left alone so `%%` inside code survives.
 */

const FENCE = /^ {0,3}(`{3,}|~{3,})/;
const INLINE_CODE = /(`+)(?:(?!\1)[\s\S])*?\1/g;

function stripProse(text: string): string {
  let out = "";
  let last = 0;
  for (const m of text.matchAll(INLINE_CODE)) {
    out += text.slice(last, m.index).replace(/%%[\s\S]*?%%/g, "");
    out += m[0];
    last = m.index + m[0].length;
  }
  return out + text.slice(last).replace(/%%[\s\S]*?%%/g, "");
}

export function stripComments(source: string): string {
  if (!source.includes("%%")) return source;
  const lines = source.split("\n");
  const chunks: string[] = [];
  let prose: string[] = [];
  let fence: string | null = null;
  let fenceLines: string[] = [];
  const flushProse = (): void => {
    if (prose.length) chunks.push(stripProse(prose.join("\n")));
    prose = [];
  };
  for (const line of lines) {
    if (fence === null) {
      const m = FENCE.exec(line);
      if (m && m[1]) {
        flushProse();
        fence = m[1];
        fenceLines = [line];
      } else {
        prose.push(line);
      }
    } else {
      fenceLines.push(line);
      const close = new RegExp(`^ {0,3}${fence[0] === "`" ? "`" : "~"}{${fence.length},}\\s*$`);
      if (close.test(line)) {
        chunks.push(fenceLines.join("\n"));
        fence = null;
        fenceLines = [];
      }
    }
  }
  if (fence !== null) chunks.push(fenceLines.join("\n"));
  flushProse();
  return chunks.join("\n");
}
