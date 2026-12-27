/** What the site keeps for a player beside their sign in: their keys, and all of it as one download. */
import { env } from "cloudflare:workers";

/** How long an account can go without use before it is deleted. */
const UNUSED_YEARS = 2;
/** The most keys a player can have. */
export const MOST_KEYS = 10;

export type Player = { id: string; name: string; discordId: string };

/** Letters and digits that read apart, and as many as a random byte divides into evenly. */
const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";

export const randomText = (length: number) =>
  Array.from(crypto.getRandomValues(new Uint8Array(length)), (byte) => ALPHABET[byte % ALPHABET.length]).join("");

const hash = async (secret: string) => {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(secret));
  return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, "0")).join("");
};

/** Makes a key, and its secret, which nothing shows again. Nothing comes back for a player who is blocked or has the most they can. */
export const makeKey = async (userId: string) => {
  const key = { id: `RU${randomText(6)}`, secret: randomText(26) };
  const made = await env.DB.prepare(
    `insert into key (id, userId, secretHash) select ?, id, ? from user
     where id = ? and discordId not in (select discordId from blocked)
     and (select count(*) from key where userId = user.id) < ${MOST_KEYS} returning id`,
  )
    .bind(key.id, await hash(key.secret), userId)
    .first();
  return made ? key : undefined;
};

export const removeKey = (userId: string, id: string) =>
  env.DB.prepare("delete from key where id = ? and userId = ?").bind(id, userId).run();

/** Counts now as the last use of a player's account. Returns the player. */
export const markUsed = (userId: string) =>
  env.DB.prepare("update user set usedAt = ? where id = ? returning id, name, discordId").bind(new Date().toISOString(), userId).first<Player>();

/** The player whose key this is, `KEY.SECRET` as RuneUI sends it. */
export const keyOwner = async (pasted: string) => {
  const [id = "", secret = ""] = pasted.split(".");
  const userId = await env.DB.prepare("select userId from key where id = ? and secretHash = ?").bind(id, await hash(secret)).first<string>("userId");
  return userId === null ? null : markUsed(userId);
};

export const isBlocked = async (discordId: string) =>
  (await env.DB.prepare("select 1 from blocked where discordId = ?").bind(discordId).first()) !== null;

export const keysOf = async (userId: string) =>
  (await env.DB.prepare("select id, madeAt from key where userId = ? order by madeAt desc").bind(userId).all<{ id: string; madeAt: string }>())
    .results;

/** Everything the site holds about a player. */
export const everythingAbout = async ({ id: userId, discordId }: Player) => {
  const rows = async (sql: string, id: string) => (await env.DB.prepare(sql).bind(id).all()).results;
  const [account] = await rows("select discordId, name, createdAt, usedAt from user where id = ?", userId);
  return {
    account,
    sessions: await rows("select createdAt, expiresAt from session where userId = ?", userId),
    keys: await rows("select id, madeAt from key where userId = ?", userId),
    profiles: await rows(
      "select code, name, purpose, listing, layout, text, imports, madeAt, updatedAt from profile where userId = ?",
      userId,
    ),
    blocked: await rows("select madeAt from blocked where discordId = ?", discordId),
  };
};

/** Deletes a player with their sessions, keys and profiles, which the database deletes along. */
export const deleteAccount = (userId: string) => env.DB.prepare("delete from user where id = ?").bind(userId).run();

/** Deletes sign ins that ended and accounts nobody used for two years. Runs at each sign in. */
export const cleanUp = async () => {
  const now = new Date();
  const longAgo = new Date(now);
  longAgo.setFullYear(now.getFullYear() - UNUSED_YEARS);
  await env.DB.batch([
    env.DB.prepare("delete from session where expiresAt < ?").bind(now.toISOString()),
    env.DB.prepare("delete from user where usedAt < ?").bind(longAgo.toISOString()),
  ]);
};
