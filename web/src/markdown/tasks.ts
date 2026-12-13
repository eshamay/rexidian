import type { MarkdownIt } from "markdown-it";

/**
 * Task lists: `- [ ]`, `- [x]`, and custom markers like `- [/]`.
 * Obsidian marks every non-space marker as checked (`is-checked`) and keeps
 * the marker in `data-task`.
 */

const MARKER = /^\[([^\]\n])\](?:[ \t]+|$)/;

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

export function tasksPlugin(md: MarkdownIt): void {
  md.core.ruler.push("obsidian_tasks", (state) => {
    const tokens = state.tokens;
    for (let i = 0; i < tokens.length - 2; i++) {
      const li = tokens[i];
      const p = tokens[i + 1];
      const inline = tokens[i + 2];
      if (!li || li.type !== "list_item_open" || p?.type !== "paragraph_open" || inline?.type !== "inline") continue;
      const first = inline.children?.[0];
      if (!first || first.type !== "text") continue;
      const m = MARKER.exec(first.content);
      if (!m || m[1] === undefined) continue;
      const mark = m[1];
      const checked = mark !== " ";

      li.attrJoin("class", "task-list-item");
      if (checked) li.attrJoin("class", "is-checked");
      li.attrSet("data-task", mark);

      first.content = first.content.slice(m[0].length);
      inline.content = inline.content.slice(m[0].length);
      const box = new state.Token("html_inline", "", 0);
      box.content = `<input class="task-list-item-checkbox" type="checkbox" data-task="${esc(mark)}" disabled${checked ? " checked" : ""}>`;
      inline.children?.unshift(box);
    }
    return true;
  });
}
