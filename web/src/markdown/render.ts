import markdownit, { type MarkdownIt } from "markdown-it";
import footnote from "markdown-it-footnote";
import mark from "markdown-it-mark";
import { blockIdsPlugin } from "./blockids";
import { calloutsPlugin } from "./callouts";
import { stripComments } from "./comments";
import type { RenderEnv } from "./env";
import { renderProperties, splitFrontmatter } from "./frontmatter";
import { fencePlugin } from "./highlight";
import { linksPlugin } from "./links";
import { mathPlugin } from "./math";
import { tagsPlugin } from "./tags";
import { tasksPlugin } from "./tasks";
import { wikilinksPlugin } from "./wikilinks";

/**
 * Obsidian Flavored Markdown to HTML for the Reading view.
 *
 * markdown-it with CommonMark + GFM tables/strikethrough, footnotes,
 * ==mark==, and Obsidian's `breaks: true` default (strictLineBreaks off),
 * plus one plugin per OFM feature under src/markdown/. Core rules run in
 * registration order, so `linksPlugin` (HTML sanitizing) goes first.
 *
 * This module has no DOM dependency, so it runs in Node for tests and in
 * the WKWebView page.
 */

export interface RenderOptions {
  /** Return true if a wikilink target (note name, no extension, without #heading) exists. Default: every link resolves. */
  resolveLink?: (target: string) => boolean;
  /** When set, render this text as Obsidian's inline title (H1 with class "inline-title") above the note. */
  inlineTitle?: string;
}

export function createRenderer(): MarkdownIt {
  const md = markdownit({
    html: true,
    linkify: true,
    breaks: true,
    typographer: false,
  });
  md.use(footnote);
  md.use(mark);
  md.use(linksPlugin);
  md.use(wikilinksPlugin);
  md.use(tagsPlugin);
  md.use(mathPlugin);
  md.use(fencePlugin);
  md.use(calloutsPlugin);
  md.use(tasksPlugin);
  md.use(blockIdsPlugin);
  return md;
}

const shared = createRenderer();

const esc = (s: string): string => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

/** Render a note to HTML wrapped in Obsidian's Reading view containers. */
export function renderNote(source: string, options: RenderOptions = {}): string {
  const fm = splitFrontmatter(source);
  const env: RenderEnv = { resolveLink: options.resolveLink };
  const body = shared.render(stripComments(fm.body), env);
  const title =
    options.inlineTitle !== undefined && options.inlineTitle !== ""
      ? `<h1 class="inline-title">${esc(options.inlineTitle)}</h1>`
      : "";
  return `<div class="markdown-rendered"><div class="sizer">${title}${renderProperties(fm)}${body}</div></div>`;
}
