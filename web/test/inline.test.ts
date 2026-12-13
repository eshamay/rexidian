import { describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";

describe("comments", () => {
  it("removes inline comments", () => {
    const html = renderNote("before %%hidden%% after");
    expect(html).toContain("before  after");
    expect(html).not.toContain("hidden");
  });

  it("removes multi-line block comments", () => {
    const html = renderNote("one\n\n%%\nsecret\nmore secret\n%%\n\ntwo");
    expect(html).not.toContain("secret");
    expect(html).toContain("<p>one</p>");
    expect(html).toContain("<p>two</p>");
  });

  it("keeps %% inside code", () => {
    expect(renderNote("`%%x%%`")).toContain("<code>%%x%%</code>");
    expect(renderNote("```\n%%x%%\n```")).toContain("%%x%%");
  });

  it("leaves an unclosed %% alone", () => {
    expect(renderNote("50%% done")).toContain("50%% done");
  });
});

describe("tags", () => {
  it("renders #tag and #nested/tag as pills", () => {
    const html = renderNote("see #fixture and #nested/tag.");
    expect(html).toContain('class="tag"');
    expect(html).toContain(">#fixture</a>");
    expect(html).toContain(">#nested/tag</a>");
  });

  it("requires a non-numeric character", () => {
    expect(renderNote("issue #123 here")).not.toContain('class="tag"');
    expect(renderNote("issue #1a here")).toContain('class="tag"');
    expect(renderNote("#2024/q1")).toContain('class="tag"');
  });

  it("skips code, headings, urls and mid-word hashes", () => {
    expect(renderNote("`#nope`")).not.toContain('class="tag"');
    expect(renderNote("```\n#nope\n```")).not.toContain('class="tag"');
    expect(renderNote("# Heading")).not.toContain('class="tag"');
    expect(renderNote("https://x.com/#anchor")).not.toContain('class="tag"');
    expect(renderNote("a#b")).not.toContain('class="tag"');
  });

  it("treats #tag at the start of a line (no space) as a tag, not a heading", () => {
    const html = renderNote("#todo later");
    expect(html).toContain('class="tag"');
    expect(html).not.toContain("<h1");
  });
});

describe("task lists", () => {
  it("renders open and done tasks", () => {
    const html = renderNote("- [ ] open\n- [x] done");
    expect(html).toContain('<li class="task-list-item" data-task=" "><input class="task-list-item-checkbox" type="checkbox" data-task=" " disabled>open</li>');
    expect(html).toContain('<li class="task-list-item is-checked" data-task="x">');
    expect(html).toContain('type="checkbox" data-task="x" disabled checked>done');
  });

  it("supports custom markers", () => {
    const html = renderNote("- [/] half\n- [-] dropped");
    expect(html).toContain('data-task="/"');
    expect(html).toContain('data-task="-"');
  });

  it("works with nesting, links and formatting", () => {
    const html = renderNote("- [ ] a **b** [[c]]\n  - [x] nested");
    expect(html).toContain("<strong>b</strong>");
    expect(html).toContain('class="internal-link"');
    expect(html.match(/task-list-item"/g) ?? []).toHaveLength(1);
    expect(html).toContain('is-checked" data-task="x"');
  });

  it("leaves plain bullets and bracket text alone", () => {
    const html = renderNote("- [link](x)\n- [text] more");
    expect(html).not.toContain("task-list-item");
  });
});

describe("block ids", () => {
  it("hides a trailing ^block-id", () => {
    const html = renderNote("A paragraph. ^block-id");
    expect(html).toContain("<p>A paragraph.</p>");
  });

  it("hides ids on list items and lone id lines", () => {
    expect(renderNote("- item ^abc123")).toContain("<li>item</li>");
    expect(renderNote("text\n\n^only")).not.toContain("only");
  });

  it("keeps carets used as exponents", () => {
    expect(renderNote("x^2 is square")).toContain("x^2 is square");
    expect(renderNote("2^10")).toContain("2^10");
  });
});

describe("external links", () => {
  it("adds external-link to http(s) links, not to relative ones", () => {
    const html = renderNote("[a](https://example.com) [b](rel/path.md) http://bare.example.com");
    expect(html.match(/class="external-link"/g)).toHaveLength(2);
    expect(html).toContain('<a href="rel/path.md">b</a>');
  });
});

describe("sanitizing raw HTML", () => {
  it("removes script elements", () => {
    const html = renderNote("<script>alert(1)</script>\n\ntext <script>x()</script> end");
    expect(html).not.toMatch(/<script/i);
    expect(html).not.toContain("alert(1)");
  });

  it("removes on* attributes and javascript: urls", () => {
    const html = renderNote('<img src="a.png" onerror="alert(1)" alt="x">\n\n<a href="javascript:alert(1)">bad</a> <b onclick=\'x()\'>b</b>');
    expect(html).not.toMatch(/onerror|onclick/i);
    expect(html).not.toContain("javascript:");
    expect(html).toContain('src="a.png"');
    expect(html).toContain('alt="x"');
  });

  it("keeps benign raw HTML", () => {
    const html = renderNote('<div class="note" data-x="1"><span>hi</span></div>');
    expect(html).toContain('<div class="note" data-x="1">');
  });

  it("does not touch escaped text that looks like markup", () => {
    expect(renderNote("`<script>x</script>`")).toContain("&lt;script&gt;x&lt;/script&gt;");
  });
});

describe("inline title", () => {
  it("renders the inline title above the body when requested", () => {
    const html = renderNote("Body", { inlineTitle: "My <Note>" });
    expect(html).toContain('<h1 class="inline-title">My &lt;Note&gt;</h1>');
    expect(html.indexOf("inline-title")).toBeLessThan(html.indexOf("<p>Body</p>"));
    expect(renderNote("Body")).not.toContain("inline-title");
  });
});
