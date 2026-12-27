/** Sign in with Discord. Of each player only their Discord id and name are kept. */
import { env } from "cloudflare:workers";
import { betterAuth } from "better-auth";
import { cleanUp, markUsed, type Player } from "./accounts";

export const auth = betterAuth({
  baseURL: { allowedHosts: ["runeui.com", "localhost:4321"], fallback: "https://runeui.com" },
  secret: env.AUTH_SECRET,
  database: env.DB,
  onAPIError: { errorURL: "/account/" },
  advanced: { ipAddress: { disableIpTracking: true } },
  session: { disableSessionRefresh: true },
  socialProviders: {
    discord: {
      clientId: env.DISCORD_CLIENT_ID,
      clientSecret: env.DISCORD_CLIENT_SECRET,
      disableDefaultScope: true,
      scope: ["identify"],
      overrideUserInfoOnSignIn: true,
      // better-auth has to have an address for each player, so their Discord id is kept as one that cannot exist.
      mapProfileToUser: ({ id, username }) => ({ name: username, email: `${id}@discord.invalid`, image: "" }),
    },
  },
  databaseHooks: {
    account: {
      create: { before: async (account) => ({ data: { ...account, accessToken: null, refreshToken: null, idToken: null } }) },
      update: { before: async (account) => ({ data: { ...account, accessToken: null, refreshToken: null, idToken: null } }) },
    },
    session: {
      create: {
        before: async (session) => ({ data: { ...session, ipAddress: null, userAgent: null } }),
        after: cleanUp,
      },
    },
  },
});

/** Sends the player to Discord, which sends them back to their account page. */
export const startSignIn = async ({ headers: from }: Request) => {
  const { headers, response } = await auth.api.signInSocial({
    body: { provider: "discord", callbackURL: "/account/", errorCallbackURL: "/account/" },
    headers: from,
    returnHeaders: true,
  });
  headers.set("location", response.url ?? "/account/");
  return new Response(null, { status: 303, headers });
};

/** Ends the session, and returns to the account page. */
export const signOut = async ({ headers: from }: Request) => {
  const { headers } = await auth.api.signOut({ headers: from, returnHeaders: true });
  headers.set("location", "/account/");
  return new Response(null, { status: 303, headers });
};

/** The player signed in, if one is, and counts it as use of their account. */
export const signedIn = async ({ headers }: Request) => {
  const session = await auth.api.getSession({ headers });
  return session && markUsed(session.user.id);
};

/** Whether this is the player who manages every profile. */
export const isAdmin = (player: Player | null) => player !== null && player.discordId === env.ADMIN_DISCORD_ID;
