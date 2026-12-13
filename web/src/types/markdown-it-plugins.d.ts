// The published @types for these plugins target the pre-v14 markdown-it
// typings and fail to typecheck against @types/markdown-it 14. Both plugins
// are plain `(md) => void` functions.
declare module "markdown-it-footnote" {
  import type { MarkdownIt } from "markdown-it";
  const footnote: (md: MarkdownIt) => void;
  export default footnote;
}

declare module "markdown-it-mark" {
  import type { MarkdownIt } from "markdown-it";
  const mark: (md: MarkdownIt) => void;
  export default mark;
}
