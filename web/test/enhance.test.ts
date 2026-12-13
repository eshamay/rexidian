// @vitest-environment happy-dom
// @vitest-environment-options {"settings":{"disableJavaScriptFileLoading":true}}
import { beforeEach, describe, expect, it, vi } from "vitest";
import { enhance } from "../src/markdown/enhance";
import { renderNote } from "../src/markdown/render";

function mount(source: string): HTMLElement {
  const root = document.createElement("div");
  root.innerHTML = renderNote(source);
  document.body.appendChild(root);
  return root;
}

beforeEach(() => {
  document.body.innerHTML = "";
  delete window.mermaid;
});

describe("enhance", () => {
  it("renders mermaid blocks through the mermaid API and themes them", async () => {
    const render = vi.fn(async (_id: string, text: string) => ({ svg: `<svg data-src="${text.length}"></svg>` }));
    const initialize = vi.fn();
    window.mermaid = { render, initialize };
    document.documentElement.dataset["theme"] = "dark";
    const root = mount("```mermaid\ngraph LR\n  A --> B\n```");
    await enhance(root);
    expect(initialize).toHaveBeenCalledWith(expect.objectContaining({ theme: "dark", startOnLoad: false }));
    expect(render).toHaveBeenCalledTimes(1);
    expect(render.mock.calls[0]?.[1]).toContain("A --> B");
    const el = root.querySelector(".mermaid");
    expect(el?.innerHTML).toContain("<svg");
    expect(el?.getAttribute("data-mermaid-state")).toBe("done");

    document.documentElement.dataset["theme"] = "light";
    const root2 = mount("```mermaid\ngraph TD\n  X --> Y\n```");
    await enhance(root2);
    expect(initialize).toHaveBeenLastCalledWith(expect.objectContaining({ theme: "default" }));
  });

  it("shows an inline error block when a diagram fails, and never rejects", async () => {
    window.mermaid = {
      initialize: () => undefined,
      render: async () => {
        throw new Error("Parse error on line 2");
      },
    };
    const root = mount("```mermaid\nnot a diagram\n```");
    await expect(enhance(root)).resolves.toBeUndefined();
    const err = root.querySelector(".mermaid-error");
    expect(err?.textContent).toContain("Parse error on line 2");
    expect(root.querySelector(".mermaid")?.getAttribute("data-mermaid-state")).toBe("error");
  });

  it("does nothing (and loads nothing) when there is no mermaid block", async () => {
    const root = mount("# plain");
    await enhance(root);
    expect(document.head.querySelector("script")).toBeNull();
  });

  it("loads mermaid.js lazily with a script tag, reporting load failure inline", async () => {
    const root = mount("```mermaid\ngraph LR\n  A --> B\n```");
    const done = enhance(root);
    await vi.waitFor(() => expect(document.head.querySelector("script")).not.toBeNull());
    const script = document.head.querySelector("script") as HTMLScriptElement;
    expect(script.src).toMatch(/mermaid\.js$/);
    script.onerror?.(new Event("error"));
    await done;
    expect(root.querySelector(".mermaid-error")?.textContent).toContain("could not load");
  });

  it("toggles collapsible callouts on title click", async () => {
    const root = mount("> [!warning]- Folded\n> hidden\n\n> [!note] Fixed\n> body");
    await enhance(root);
    const callouts = root.querySelectorAll<HTMLElement>(".callout");
    const folded = callouts[0] as HTMLElement;
    const fixed = callouts[1] as HTMLElement;
    expect(folded.classList.contains("is-collapsed")).toBe(true);
    (folded.querySelector(".callout-title-inner") as HTMLElement).click();
    expect(folded.classList.contains("is-collapsed")).toBe(false);
    (folded.querySelector(".callout-title") as HTMLElement).click();
    expect(folded.classList.contains("is-collapsed")).toBe(true);
    (fixed.querySelector(".callout-title") as HTMLElement).click();
    expect(fixed.classList.contains("is-collapsed")).toBe(false);
    // enhancing twice must not double-toggle
    await enhance(root);
    (folded.querySelector(".callout-title") as HTMLElement).click();
    expect(folded.classList.contains("is-collapsed")).toBe(false);
  });
});
