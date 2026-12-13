import { parse } from "yaml";
import { icon } from "./icons";

/**
 * YAML frontmatter to Obsidian's Properties block. A note with no
 * properties shows nothing; the raw YAML is never shown in Reading view.
 */

export interface Frontmatter {
  /** Parsed properties; null when there is no block or it failed to parse. */
  data: Record<string, unknown> | null;
  /** True when a block existed but was not a valid YAML mapping. */
  invalid: boolean;
  /** Markdown after the block (the whole source when there is no block). */
  body: string;
}

const BLOCK = /^\uFEFF?---[ \t]*\r?\n(?:([\s\S]*?)\r?\n)?(?:---|\.\.\.)[ \t]*(?:\r?\n|$)/;

export function splitFrontmatter(source: string): Frontmatter {
  const m = BLOCK.exec(source);
  if (!m) return { data: null, invalid: false, body: source };
  const body = source.slice(m[0].length);
  const yaml = m[1] ?? "";
  if (yaml.trim() === "") return { data: {}, invalid: false, body };
  try {
    const value: unknown = parse(yaml);
    if (value === null) return { data: {}, invalid: false, body }; // comments only
    if (typeof value !== "object" || Array.isArray(value)) {
      return { data: null, invalid: true, body };
    }
    return { data: value as Record<string, unknown>, invalid: false, body };
  } catch {
    return { data: null, invalid: true, body };
  }
}

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const LIST_KEYS = new Set(["tags", "tag", "aliases", "alias", "cssclasses", "cssclass"]);
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const DATETIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/;

type PropType = "text" | "multitext" | "tags" | "checkbox" | "number" | "date" | "datetime";

function typeOf(key: string, value: unknown): PropType {
  if (key === "tags" || key === "tag") return "tags";
  if (Array.isArray(value) || LIST_KEYS.has(key)) return "multitext";
  if (typeof value === "boolean") return "checkbox";
  if (typeof value === "number") return "number";
  if (typeof value === "string") {
    if (DATE.test(value)) return "date";
    if (DATETIME.test(value)) return "datetime";
  }
  return "text";
}

const TYPE_ICON: Record<PropType, string> = {
  text: "align-left",
  multitext: "list",
  tags: "tag",
  checkbox: "check-square",
  number: "binary",
  date: "calendar",
  datetime: "calendar",
};

function scalar(value: unknown): string {
  if (value === null || value === undefined) return "";
  if (typeof value === "object") return JSON.stringify(value);
  return String(value);
}

function pills(values: unknown[], tags: boolean): string {
  const items = values
    .map(scalar)
    .filter((v) => v !== "")
    .map((v) => {
      const label = tags ? v.replace(/^#/, "") : v;
      return `<div class="multi-select-pill${tags ? " is-tag" : ""}"><div class="multi-select-pill-content"><span>${esc(label)}</span></div></div>`;
    });
  return `<div class="multi-select-container">${items.join("")}</div>`;
}

function valueHtml(type: PropType, value: unknown): string {
  switch (type) {
    case "tags":
    case "multitext": {
      const list = Array.isArray(value) ? value : value === null || value === undefined ? [] : [value];
      return pills(list, type === "tags");
    }
    case "checkbox":
      return `<input class="metadata-input-checkbox" type="checkbox" disabled${value === true ? " checked" : ""}>`;
    default:
      return `<div class="metadata-input-longtext">${esc(scalar(value))}</div>`;
  }
}

/** Properties block HTML; empty string when there is nothing to show. */
export function renderProperties(fm: Frontmatter): string {
  if (fm.invalid) {
    return '<div class="metadata-container"><div class="metadata-error">Invalid properties</div></div>';
  }
  if (!fm.data) return "";
  const keys = Object.keys(fm.data);
  if (keys.length === 0) return "";
  const rows = keys
    .map((key) => {
      const value = fm.data?.[key];
      const type = typeOf(key, value);
      return (
        `<div class="metadata-property" data-property-key="${esc(key)}" data-property-type="${type}">` +
        `<div class="metadata-property-key"><span class="metadata-property-icon">${icon(TYPE_ICON[type])}</span>` +
        `<span class="metadata-property-key-text">${esc(key)}</span></div>` +
        `<div class="metadata-property-value">${valueHtml(type, value)}</div></div>`
      );
    })
    .join("");
  return `<div class="metadata-container"><div class="metadata-properties">${rows}</div></div>`;
}
