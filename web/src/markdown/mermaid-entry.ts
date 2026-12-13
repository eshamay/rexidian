// Entry for the lazily loaded dist/mermaid.js. It only publishes the mermaid
// API on `window`; enhance() calls it. Kept out of index.html because mermaid
// is several MB.
import mermaid from "mermaid";

(globalThis as { mermaid?: unknown }).mermaid = mermaid;
