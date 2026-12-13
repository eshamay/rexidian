// Must be imported before "prismjs": stops Prism from auto-highlighting the
// document on load (it would re-run over our already highlighted output) and
// from installing a worker message handler.
(globalThis as { Prism?: unknown }).Prism = { manual: true, disableWorkerMessageHandler: true };
