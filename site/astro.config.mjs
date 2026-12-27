import cloudflare from "@astrojs/cloudflare";
import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "astro/config";

/** Pages are built ahead unless they set `prerender = false`, which Cloudflare then draws for each request. */
export default defineConfig({
  site: "https://runeui.com",
  session: false,
  adapter: cloudflare({ imageService: "compile", prerenderEnvironment: "node" }),
  vite: { plugins: [tailwindcss()] },
});
