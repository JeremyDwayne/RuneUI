import { defineConfig } from "cf/config";

/** How Cloudflare serves the files that `pnpm build` writes to `dist`. `cf deploy ./dist` publishes them. */
export default defineConfig({
  worker: {
    name: "runeui",
    compatibilityDate: "2026-12-01",
    assets: { notFoundHandling: "404-page" },
  },
});
