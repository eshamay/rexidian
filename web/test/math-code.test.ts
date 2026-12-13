import { describe, expect, it } from "vitest";
import { renderNote } from "../src/markdown/render";

describe("math", () => {
  it("renders inline math with KaTeX", () => {
    const html = renderNote("so $e^{i\\pi} + 1 = 0$ holds");
    expect(html).toContain('<span class="math math-inline"><span class="katex">');
  });

  it("renders block math, single and multi line", () => {
    const multi = renderNote("$$\n\\int_0^1 x^2 dx = \\frac{1}{3}\n$$");
    expect(multi).toContain('<div class="math math-block"><span class="katex-display">');
    const single = renderNote("$$ a^2 + b^2 = c^2 $$");
    expect(single).toContain('<div class="math math-block">');
  });

  it("does not treat prices as math", () => {
    const html = renderNote("It costs $5 and $10 total.");
    expect(html).not.toContain("katex");
    expect(html).toContain("$5 and $10");
    expect(renderNote("pay $5, then $ 6 $")).not.toContain("katex");
  });

  it("rejects closing dollar before a digit or after a space", () => {
    expect(renderNote("$a $1")).not.toContain("katex");
    expect(renderNote("$a$1")).not.toContain("katex");
    expect(renderNote("$ a$")).not.toContain("katex");
  });

  it("ignores math in code and escaped dollars", () => {
    expect(renderNote("`$x$`")).not.toContain("katex");
    expect(renderNote("\\$x\\$")).not.toContain("katex");
  });

  it("renders inline $$ in a paragraph as display math", () => {
    expect(renderNote("see $$x^2$$ here")).toContain("math-block");
  });

  it("shows invalid TeX inline instead of throwing", () => {
    expect(() => renderNote("$\\badmacro{$")).not.toThrow();
  });
});

describe("code highlighting", () => {
  it("emits Prism token classes", () => {
    const html = renderNote('```python\ndef f():\n    return "x"\n```');
    expect(html).toContain('<pre class="language-python"><code class="language-python">');
    expect(html).toContain('<span class="token keyword">def</span>');
    expect(html).toContain('<span class="token string">');
  });

  it("handles aliases, unknown languages and no language", () => {
    expect(renderNote("```js\nconst a = 1;\n```")).toContain('token keyword">const');
    expect(renderNote("```ts\nlet a: number = 1;\n```")).toContain("token keyword");
    expect(renderNote("```zsh\necho hi\n```")).toContain("token");
    const unknown = renderNote("```nolang\n<b>&\n```");
    expect(unknown).toContain("&lt;b&gt;&amp;");
    expect(unknown).not.toContain("token");
    expect(renderNote("```\nplain\n```")).toContain("<pre><code>plain\n</code></pre>");
  });

  it("escapes code without a grammar", () => {
    expect(renderNote("```text\n<script>x</script>\n```")).not.toMatch(/<script/);
  });
});

describe("mermaid fences", () => {
  it("renders a placeholder with the escaped source", () => {
    const html = renderNote("```mermaid\ngraph LR\n  A --> B\n```");
    expect(html).toContain('<div class="mermaid" data-mermaid-state="pending">graph LR');
    expect(html).toContain("A --&gt; B");
    expect(html).not.toContain("<pre");
  });
});
