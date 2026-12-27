import { fileURLToPath } from "node:url";
import { defineConfig } from "vitest/config";

/** Specs run on Node, where a local database stands in for what the Worker is given. */
export default defineConfig({
  resolve: { alias: { "cloudflare:workers": fileURLToPath(new URL("src/server/testing.ts", import.meta.url)) } },
});
