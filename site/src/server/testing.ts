/** What specs of the server run on: its `env` over an empty local database, and players to sign in as. */
import { convertV4MiniflareOptions, Miniflare } from "miniflare";
import { afterAll, vi } from "vitest";
import migration from "../../migrations/0001_accounts.sql?raw";

export const SITE = "https://runeui.com";

const worker = new Miniflare(
  convertV4MiniflareOptions({ modules: true, script: "export default {}", d1Databases: ["DB"], compatibilityDate: "2026-12-01" }),
);
afterAll(() => worker.dispose());

const DB = (await worker.getD1Database("DB")) as unknown as D1Database;
await DB.batch(
  migration
    .replace(/--.*/g, "")
    .split(";")
    .filter((statement) => statement.trim())
    .map((statement) => DB.prepare(statement)),
);

export const env = {
  DB,
  REQUESTS: { limit: vi.fn(async () => ({ success: true })) },
  AUTH_SECRET: "a".repeat(40),
  DISCORD_CLIENT_ID: "client",
  DISCORD_CLIENT_SECRET: "secret",
  ADMIN_DISCORD_ID: "1",
};

/** Signs a player in through a stand-in for Discord. Returns what their browser would send from then on. */
export const signIn = async (discordId: string, name: string) => {
  const { auth, startSignIn } = await import("./auth");
  vi.stubGlobal("fetch", async (url: string | URL) =>
    String(url).includes("/oauth2/token")
      ? Response.json({ access_token: "token", refresh_token: "refresh", token_type: "Bearer", expires_in: 600, scope: "identify" })
      : Response.json({ id: discordId, username: name, discriminator: "0", avatar: null, email: "player@example.com" }),
  );
  const cookies = (response: Response) =>
    response.headers
      .getSetCookie()
      .map((cookie) => cookie.split(";")[0])
      .join("; ");
  const start = await startSignIn(new Request(`${SITE}/account/`, { headers: { host: "runeui.com" } }));
  const asked = new URL(start.headers.get("location") ?? "").searchParams;
  const callback = `${asked.get("redirect_uri")}?code=code&state=${asked.get("state")}`;
  const back = await auth.handler(
    new Request(callback, { headers: { cookie: cookies(start), "user-agent": "browser", "cf-connecting-ip": "192.0.2.1" } }),
  );
  vi.unstubAllGlobals();
  return { asked, start, back, headers: { cookie: cookies(back) } };
};

/** A player who signed in, with the headers of their browser and those RuneUI sends with a key of theirs. */
export const player = async (discordId: string, name = "sample_player") => {
  const { makeKey } = await import("./accounts");
  const { signedIn } = await import("./auth");
  const { headers } = await signIn(discordId, name);
  const found = await signedIn(new Request(`${SITE}/account/`, { headers }));
  if (!found) throw new Error("not signed in");
  const key = await makeKey(found.id);
  return { ...found, key, headers, game: { authorization: `Bearer ${key?.id}.${key?.secret}` } };
};
