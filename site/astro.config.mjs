import tailwindcss from "@tailwindcss/vite";
import { defineConfig } from "astro/config";

export default defineConfig({
  site: "https://runeui.com",
  vite: { plugins: [tailwindcss()] },
});
