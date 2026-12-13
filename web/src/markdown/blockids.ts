import type { MarkdownIt } from "markdown-it";

/** Trailing ` ^block-id` markers are hidden in Reading view. */

const TRAILING = /(?:^|[ \t]+)\^[A-Za-z0-9-]+[ \t]*$/;

export function blockIdsPlugin(md: MarkdownIt): void {
  md.core.ruler.push("obsidian_block_ids", (state) => {
    for (const t of state.tokens) {
      if (t.type !== "inline" || !t.children || t.children.length === 0) continue;
      const last = t.children[t.children.length - 1];
      if (!last || last.type !== "text") continue;
      const m = TRAILING.exec(last.content);
      if (!m) continue;
      // `**x**^2`: a caret glued to the previous token is not a block id.
      if (m.index === 0 && !m[0].startsWith(" ") && !m[0].startsWith("\t") && t.children.length > 1) continue;
      last.content = last.content.replace(TRAILING, "");
      t.content = t.content.replace(TRAILING, "");
      if (last.content === "") t.children.pop();
    }
    return true;
  });
}
