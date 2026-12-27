import { env, player, signIn } from "./testing";
import { expect, test } from "vitest";
import { deleteAccount, everythingAbout, keyOwner, makeKey, removeKey } from "./accounts";

test("a sign in keeps the Discord id and name, and no email, token, address or browser", async () => {
  const { asked, start, back } = await signIn("42", "sample_player");
  expect([asked.get("scope"), asked.get("redirect_uri")]).toEqual(["identify", "https://runeui.com/api/auth/callback/discord"]);
  expect(back.headers.get("location")).toBe("/account/");
  const set = [...start.headers.getSetCookie(), ...back.headers.getSetCookie()].filter((cookie) => !cookie.includes("Max-Age=0"));
  expect(set.map((cookie) => [cookie.split("=")[0], /Max-Age=\d+/.exec(cookie)?.[0], /; Secure/.test(cookie)])).toEqual([
    ["__Secure-better-auth.oauth_state", "Max-Age=600", true],
    ["__Secure-better-auth.session_token", "Max-Age=604800", true],
  ]);
  expect(await env.DB.prepare("select name, discordId, email, image from user").first()).toEqual({
    name: "sample_player",
    discordId: "42",
    email: "42@discord.invalid",
    image: "",
  });
  const { id, userId, createdAt, updatedAt, ...account } = (await env.DB.prepare("select * from account").first()) ?? {};
  expect(account).toEqual({
    accountId: "42",
    providerId: "discord",
    accessToken: null,
    refreshToken: null,
    idToken: null,
    accessTokenExpiresAt: null,
    refreshTokenExpiresAt: null,
    scope: null,
    password: null,
  });
  expect(await env.DB.prepare("select ipAddress, userAgent from session").first()).toEqual({ ipAddress: null, userAgent: null });
});

test("a later sign in takes the player's new name and still keeps no token", async () => {
  await player("43", "old_name");
  expect((await player("43", "new_name")).name).toBe("new_name");
  const kept = env.DB.prepare("select count(*) as n from account where coalesce(accessToken, refreshToken, accessTokenExpiresAt, scope) is not null");
  expect(await kept.first("n")).toBe(0);
});

test("a key works until it is removed, and only with its own secret, which is not stored", async () => {
  const { id, key } = await player("44");
  const line = `${key?.id}.${key?.secret}`;
  expect(await keyOwner(line)).toMatchObject({ id });
  expect(await keyOwner(`${line}X`)).toBeNull();
  expect(JSON.stringify(await env.DB.prepare("select * from key where userId = ?").bind(id).all())).not.toContain(key?.secret);
  await removeKey(id, key?.id ?? "");
  expect(await keyOwner(line)).toBeNull();
});

test("the download holds the whole account, and nothing is left of it after a delete", async () => {
  const someone = await player("45");
  expect(await everythingAbout(someone)).toMatchObject({
    account: { discordId: "45", name: "sample_player" },
    sessions: [{}],
    keys: [{ id: someone.key?.id }],
    profiles: [],
  });
  await deleteAccount(someone.id);
  expect(await everythingAbout(someone)).toEqual({ account: undefined, sessions: [], keys: [], profiles: [], blocked: [] });
  expect(await env.DB.prepare("select count(*) as n from account where userId = ?").bind(someone.id).first("n")).toBe(0);
});

test("a player makes at most 10 keys", async () => {
  const { id } = await player("48");
  for (let i = 1; i < 10; i++) expect(await makeKey(id)).toBeDefined();
  expect(await makeKey(id)).toBeUndefined();
});

test("a sign in deletes accounts nobody used for two years, except the one that signs in", async () => {
  const [gone, back] = [await player("46"), await player("47")];
  await env.DB.prepare("update user set usedAt = '2020-01-01T00:00:00.000Z' where id in (?, ?)").bind(gone.id, back.id).run();
  expect((await player("47")).id).toBe(back.id);
  expect(await env.DB.prepare("select id from user where id = ?").bind(gone.id).first()).toBeNull();
});
