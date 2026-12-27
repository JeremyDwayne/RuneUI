/** Managing every shared profile, which only the player in the ADMIN_DISCORD_ID secret can. */
import { env } from "cloudflare:workers";
import { isAdmin, signedIn } from "./auth";
import { COLUMNS, type Listing, type Profile } from "./profiles";

const MOST_ROWS = 200;

/** What the admin page can show and do, or nothing when the request is not the admin's. */
export const openAdmin = async (request: Request) => {
  if (!isAdmin(await signedIn(request))) return undefined;

  const review = (code: string, to: Listing) => env.DB.prepare("update profile set review = ? where code = ?").bind(to, code).run();
  return {
    /** How many profiles there are of each listing. */
    counts: async () => {
      const { results } = await env.DB.prepare("select listing, count(*) as n from profile group by listing").all<{ listing: Listing; n: number }>();
      return Object.fromEntries(results.map(({ listing, n }) => [listing, n])) as Partial<Record<Listing, number>>;
    },
    /** Profiles whose name, purpose, player or code holds `search`, those that wait first. */
    profiles: async (listing: string | null, search: string) =>
      (
        await env.DB.prepare(
          `select ${COLUMNS}, player, discordId from profile join (select id, name as player, discordId from user) on id = userId
           where (?1 is null or listing = ?1)
           and (instr(lower(name || ' ' || purpose || ' ' || player), lower(?2)) > 0 or instr(code, upper(replace(?2, '-', ''))) > 0)
           order by listing = 'waiting' desc, updatedAt desc limit ${MOST_ROWS}`,
        )
          .bind(listing, search)
          .all<Profile & { player: string; discordId: string }>()
      ).results,
    /** Blocked players. One who deleted their account has no name. */
    blocked: async () =>
      (
        await env.DB.prepare(
          "select blocked.discordId, name, madeAt from blocked left join user on user.discordId = blocked.discordId order by madeAt desc",
        ).all<{ discordId: string; name: string | null; madeAt: string }>()
      ).results,
    /** What each button does, to a profile by its code or to a player by their Discord id. */
    actions: {
      approve: (code: string) => review(code, "public"),
      takeOff: (code: string) => review(code, "off"),
      delete: (code: string) => env.DB.prepare("delete from profile where code = ?").bind(code).run(),
      block: (discordId: string) => {
        const user = "userId = (select id from user where discordId = ?)";
        return env.DB.batch([
          env.DB.prepare("insert or ignore into blocked (discordId) values (?)").bind(discordId),
          env.DB.prepare(`delete from key where ${user}`).bind(discordId),
          env.DB.prepare(`update profile set review = 'off' where ${user}`).bind(discordId),
        ]);
      },
      unblock: (discordId: string) => env.DB.prepare("delete from blocked where discordId = ?").bind(discordId).run(),
    },
  };
};
