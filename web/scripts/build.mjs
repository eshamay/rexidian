// Builds the web core:
//   dist/index.html   self-contained page (JS, CSS, KaTeX CSS + fonts as data URLs)
//   dist/mermaid.js   mermaid, loaded lazily by enhance() when a note has a mermaid block
//   dist/fixture.html fixtures/obsidian-sample.md pre-rendered, for a quick browser check
// Run with `npm run build` from web/.
import { build } from "esbuild";
import { mkdir, readFile, stat, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createRequire } from "node:module";
import { createHash } from "node:crypto";

const webDir = join(dirname(fileURLToPath(import.meta.url)), "..");
const dist = join(webDir, "dist");
await mkdir(dist, { recursive: true });
const require = createRequire(import.meta.url);

// Prism reads `global` to publish itself; browsers only have `globalThis`.
const define = { global: "globalThis" };

// Browser bundle (IIFE so it can be inlined in a <script> tag).
const page = await build({
  entryPoints: [join(webDir, "src/index.ts")],
  bundle: true,
  format: "iife",
  platform: "browser",
  target: "safari17",
  minify: true,
  write: false,
  define,
});
// A literal "</script" inside the bundle would end the inline script early.
const js = page.outputFiles[0].text.split("</script").join("<\\/script");

// Lazy mermaid bundle, loaded by enhance() only for notes that contain a mermaid block.
await build({
  entryPoints: [join(webDir, "src/markdown/mermaid-entry.ts")],
  bundle: true,
  format: "iife",
  platform: "browser",
  target: "safari17",
  minify: true,
  legalComments: "none",
  outfile: join(dist, "mermaid.js"),
  define: { "process.env.NODE_ENV": '"production"' },
});

// KaTeX CSS with the woff2 fonts inlined (Safari/WKWebView supports woff2; drop woff/ttf).
const katexDir = dirname(require.resolve("katex/package.json"));
let katexCss = await readFile(join(katexDir, "dist/katex.min.css"), "utf8");
katexCss = katexCss.replace(/,url\(fonts\/[^)]+\.woff\) format\("woff"\)/g, "").replace(/,url\(fonts\/[^)]+\.ttf\) format\("truetype"\)/g, "");
const fontFiles = [...new Set([...katexCss.matchAll(/url\(fonts\/([^)]+\.woff2)\)/g)].map((m) => m[1]))];
for (const file of fontFiles) {
  const data = await readFile(join(katexDir, "dist/fonts", file));
  katexCss = katexCss.split(`url(fonts/${file})`).join(`url(data:font/woff2;base64,${data.toString("base64")})`);
}

const css = (await readFile(join(webDir, "src/styles/obsidian.css"), "utf8")) + "\n" + katexCss;
const template = await readFile(join(webDir, "src/page.html"), "utf8");

// Split/join instead of String.replace so `$` sequences in the bundle stay literal.
const inline = (html, marker, content) => html.split(marker).join(content);
// The page's Content-Security-Policy allows the inline bundle by its SHA-256 hash.
const scriptHash = "sha256-" + createHash("sha256").update(js, "utf8").digest("base64");
const indexHtml = inline(
  inline(inline(template, "/*__REXIDIAN_CSS__*/", css), "/*__REXIDIAN_JS__*/", js),
  "__REXIDIAN_SCRIPT_HASH__",
  scriptHash,
);
await writeFile(join(dist, "index.html"), indexHtml);

// Node bundle of the renderer, used to pre-render the fixture.
const nodeEntry = join(dist, "render.node.mjs");
await build({
  entryPoints: [join(webDir, "src/markdown/render.ts")],
  bundle: true,
  format: "esm",
  platform: "node",
  outfile: nodeEntry,
  // CommonJS dependencies (yaml, prismjs) call require() inside an ESM bundle.
  banner: { js: "import { createRequire as __cr } from 'node:module'; const require = __cr(import.meta.url);" },
});
const { renderNote } = await import(pathToFileURL(nodeEntry).href);
const fixture = await readFile(join(webDir, "../fixtures/obsidian-sample.md"), "utf8");
const preview = template
  .split("/*__REXIDIAN_CSS__*/").join(css)
  .split("<script>/*__REXIDIAN_JS__*/</script>").join("")
  .split('<div id="rexidian-root"></div>').join(`<div id="rexidian-root">${renderNote(fixture)}</div>`);
await writeFile(join(dist, "fixture.html"), preview);

const kib = async (file) => `${((await stat(join(dist, file))).size / 1024).toFixed(1)} KiB`;
console.log(`web/dist/index.html (${await kib("index.html")})`);
console.log(`web/dist/mermaid.js (${await kib("mermaid.js")})`);
console.log("web/dist/fixture.html");
