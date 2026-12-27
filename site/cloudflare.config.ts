import { bindings, defineConfig } from "cf/config";

/** The Worker that serves runeui.com, its database and its secrets. `cf deploy` builds and publishes it. */
export default defineConfig({
  worker: {
    name: "runeui",
    compatibilityDate: "2026-12-01",
    compatibilityFlags: ["nodejs_compat"],
    observability: { logs: { enabled: true, invocationLogs: false }, redactQueryString: true },
    env: {
      DB: bindings.d1({ name: "runeui", jurisdiction: "eu" }),
      REQUESTS: bindings.rateLimit({ namespace: "1", simple: { limit: 30, period: 60 } }),
      AUTH_SECRET: bindings.secret(),
      DISCORD_CLIENT_ID: bindings.secret(),
      DISCORD_CLIENT_SECRET: bindings.secret(),
      ADMIN_DISCORD_ID: bindings.secret(),
    },
  },
});
