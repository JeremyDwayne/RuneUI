/** The profiles players share, each found by its code. */
import { env } from "cloudflare:workers";
import { randomText } from "./accounts";

/** Who a profile is for: the players with its code, or everyone once the admin has approved it. `off` is taken off the list. */
export type Listing = "private" | "waiting" | "public" | "off";

/** What a player sends to share a profile. `layout` is where its parts sit on their screen, as `readLayout` takes it. */
export type Draft = { isPublic: boolean; name: string; purpose: string; layout: string; text: string };

export type Profile = Omit<Draft, "isPublic" | "text"> & { code: string; listing: Listing; imports: number; updatedAt: string; fits: number };

/** The most profiles a player can share. */
const MOST = 50;
/** The most characters the game's text field holds, so the longest profile that Copy text can hand over. */
const TEXT_FIELD = 9999;
const PAGE = 24;

export const COLUMNS = `code, name, purpose, layout, listing, imports, updatedAt, length(text) <= ${TEXT_FIELD} as fits`;

/** Shares a new profile. Nothing comes back for a player who shares the most they can. */
export const share = (userId: string, { isPublic, name, purpose, layout, text }: Draft) =>
  env.DB.prepare(
    `insert into profile (code, userId, public, name, purpose, layout, text) select ?1, ?2, ?3, ?4, ?5, ?6, ?7
     where (select count(*) from profile where userId = ?2) < ${MOST} returning code, listing`,
  )
    .bind(randomText(8), userId, Number(isPublic), name, purpose, layout, text)
    .first<{ code: string; listing: Listing }>();

/** Replaces a player's own profile at once. One taken off the list waits for approval again when they ask for the list. */
export const update = (userId: string, code: string, { isPublic, name, purpose, layout, text }: Draft) =>
  env.DB.prepare(
    `update profile set public = ?3, name = ?4, purpose = ?5, layout = ?6, text = ?7, updatedAt = ?8,
     review = iif(review = 'off' and ?3, 'waiting', review) where code = ?1 and userId = ?2 returning code, listing`,
  )
    .bind(code, userId, Number(isPublic), name, purpose, layout, text, new Date().toISOString())
    .first<{ code: string; listing: Listing }>();

export const stopSharing = (userId: string, code: string) =>
  env.DB.prepare("delete from profile where code = ? and userId = ? returning code").bind(code, userId).first<{ code: string }>();

/** A player's own profile, by its code. */
export const sharedAs = (userId: string, code: string) =>
  env.DB.prepare("select code, listing from profile where code = ? and userId = ?").bind(code, userId).first<{ code: string; listing: Listing }>();

/** Whether a profile has this code, whoever shares it. */
export const isShared = async (code: string) => (await env.DB.prepare("select 1 from profile where code = ?").bind(code).first()) !== null;

/** The text of the profile with this code, for this player: an import, unless it is their own, and use of its owner's account. */
export const importText = async (userId: string, code: string) => {
  const [profile] = await env.DB.batch<{ text: string }>([
    env.DB.prepare("update profile set imports = imports + (userId <> ?) where code = ? returning text").bind(userId, code),
    env.DB.prepare("update user set usedAt = ? where id = (select userId from profile where code = ?)").bind(new Date().toISOString(), code),
  ]);
  return profile?.results[0]?.text;
};

/** The text of a listed profile that the game's text field can hold. */
export const listedText = (code: string) =>
  env.DB.prepare(`select text from profile where code = ? and listing = 'public' and length(text) <= ${TEXT_FIELD}`).bind(code).first<string>("text");

export const profilesOf = async (userId: string) =>
  (await env.DB.prepare(`select ${COLUMNS} from profile where userId = ? order by updatedAt desc`).bind(userId).all<Profile>()).results;

/** A page of the public list, from 0, most imported first, and whether another follows. */
export const listed = async (search: string, page: number) => {
  const { results } = await env.DB.prepare(
    `select ${COLUMNS} from profile where listing = 'public' and instr(lower(name || ' ' || purpose), lower(?)) > 0
     order by imports desc, updatedAt desc limit ${PAGE + 1} offset ?`,
  )
    .bind(search, page * PAGE)
    .all<Profile>();
  return { profiles: results.slice(0, PAGE), more: results.length > PAGE };
};

/** A code as it is stored, from one as a player may type it. */
export const readCode = (typed: string) =>
  typed
    .toUpperCase()
    .replace(/[^0-9A-Z]/g, "")
    .replace(/O/g, "0")
    .replace(/[IL]/g, "1");

/** A code as it is shown: K7QM-2XDP. */
export const showCode = (code: string) => `${code.slice(0, 4)}-${code.slice(4)}`;
