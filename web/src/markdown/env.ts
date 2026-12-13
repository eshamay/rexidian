import type { Env } from "markdown-it";

/** Per-render state passed to markdown-it as `env`. */
export interface RenderEnv extends Env {
  /** Return true if a wikilink target (note name, no extension, without #heading) exists. */
  resolveLink?: ((target: string) => boolean) | undefined;
}
