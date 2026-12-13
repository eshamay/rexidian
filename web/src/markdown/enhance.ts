/**
 * DOM pass after `renderNote` output is inserted: wires callout folding and
 * renders mermaid diagrams. Mermaid is a separate script (mermaid.js, next to
 * index.html) loaded only when the page contains a mermaid block.
 */

interface MermaidApi {
  initialize(config: Record<string, unknown>): void;
  render(id: string, text: string): Promise<{ svg: string }>;
}

declare global {
  interface Window {
    mermaid?: MermaidApi;
  }
}

let mermaidUrl: string | undefined;
let mermaidLoad: Promise<MermaidApi> | undefined;
let counter = 0;

/** Override where mermaid.js is loaded from. Default: `mermaid.js` next to the page's own URL. */
export function setMermaidUrl(url: string): void {
  mermaidUrl = url;
  mermaidLoad = undefined;
}

function loadMermaid(): Promise<MermaidApi> {
  if (window.mermaid) return Promise.resolve(window.mermaid);
  mermaidLoad ??= new Promise<MermaidApi>((resolve, reject) => {
    const script = document.createElement("script");
    // `location.href`, not a relative src: the host may set a <base> for note images.
    script.src = mermaidUrl ?? new URL("mermaid.js", location.href).href;
    script.onload = () => (window.mermaid ? resolve(window.mermaid) : reject(new Error("mermaid.js loaded but defined no mermaid global")));
    script.onerror = () => {
      mermaidLoad = undefined;
      reject(new Error(`could not load ${script.src}`));
    };
    document.head.appendChild(script);
  });
  return mermaidLoad;
}

const folding = new WeakSet<HTMLElement>();

function wireCalloutFolding(root: HTMLElement): void {
  if (folding.has(root)) return;
  folding.add(root);
  root.addEventListener("click", (event) => {
    const target = event.target;
    if (!(target instanceof Element)) return;
    const title = target.closest(".callout-title");
    const callout = title?.parentElement;
    if (!callout || !callout.classList.contains("is-collapsible")) return;
    callout.classList.toggle("is-collapsed");
  });
}

function showError(el: HTMLElement, message: string): void {
  el.dataset["mermaidState"] = "error";
  const box = document.createElement("div");
  box.className = "mermaid-error";
  box.textContent = `Mermaid: ${message}`;
  el.appendChild(box);
}

async function renderMermaid(root: HTMLElement): Promise<void> {
  const nodes = Array.from(root.querySelectorAll<HTMLElement>('div.mermaid[data-mermaid-state="pending"]'));
  if (nodes.length === 0) return;
  let mermaid: MermaidApi;
  try {
    mermaid = await loadMermaid();
    const dark = document.documentElement.dataset["theme"] === "dark";
    const font = getComputedStyle(document.documentElement).getPropertyValue("--font-text").trim();
    mermaid.initialize({
      startOnLoad: false,
      theme: dark ? "dark" : "default",
      securityLevel: "strict",
      ...(font ? { fontFamily: font } : {}),
    });
  } catch (error) {
    for (const el of nodes) showError(el, error instanceof Error ? error.message : String(error));
    return;
  }
  for (const el of nodes) {
    const source = el.textContent ?? "";
    const id = `rexidian-mermaid-${++counter}`;
    try {
      const { svg } = await mermaid.render(id, source);
      el.innerHTML = svg;
      el.dataset["mermaidState"] = "done";
    } catch (error) {
      document.getElementById(`d${id}`)?.remove();
      document.getElementById(id)?.remove();
      showError(el, error instanceof Error ? error.message : String(error));
    }
  }
}

/** Resolves when done; never rejects. */
export async function enhance(root: HTMLElement): Promise<void> {
  try {
    wireCalloutFolding(root);
    await renderMermaid(root);
  } catch (error) {
    console.error("rexidian: enhance failed", error);
  }
}
