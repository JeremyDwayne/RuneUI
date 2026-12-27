import { env, player, SITE } from "./testing";
import { expect, test } from "vitest";
import { removeKey } from "./accounts";
import { openAdmin } from "./admin";
import { listed, listedText } from "./profiles";
import { answer } from "./requests";

type Game = Awaited<ReturnType<typeof player>>;

const draft = (listing = "private", name = "Zuk 1440p", text = "RuneUI:2:{}") =>
  `${listing}\n${name}\nZuk and other solo bosses\nplayer 340 620 130 70;target 530 620 130 70;\n${text}`;

/** Sends a request as RuneUI does, and returns its status and words. */
const send = async ({ game }: Pick<Game, "game">, path: string, body?: string) => {
  const response = await answer(new Request(`${SITE}/api/${path}`, body === undefined ? { headers: game } : { method: "POST", headers: game, body }));
  return [response.status, await response.text()] as const;
};

const share = async (from: Game, body = draft()) => {
  const [status, words] = await send(from, "profiles", body);
  expect(status).toBe(200);
  const [code = "", listing] = words.split(" ");
  return { code, listing };
};

const names = async (search = "") => (await listed(search, 0)).profiles.map(({ name }) => name);

const adminOf = async ({ headers }: Pick<Game, "headers">) => openAdmin(new Request(`${SITE}/admin/`, { headers }));

test("a key is checked, and a wrong or removed one is refused", async () => {
  const someone = await player("2");
  expect(await send(someone, "key")).toEqual([200, ""]);
  expect(await send({ game: { authorization: "Bearer RUAAAAAA.wrong" } }, "key")).toEqual([401, ""]);
  await removeKey(someone.id, someone.key?.id ?? "");
  expect(await send(someone, "profiles", draft())).toEqual([401, ""]);
});

test("a shared profile of 100,000 characters comes back the same by its code, however it is typed", async () => {
  const [owner, friend] = [await player("3"), await player("4")];
  const text = `RuneUI:2:${"é".repeat(99_991)}`;
  const { code, listing } = await share(owner, draft("private", "Zuk", text));
  expect(listing).toBe("private");
  expect(await send(friend, `profiles/${code.slice(0, 4).toLowerCase()}-${code.slice(4)}`)).toEqual([200, text]);
  expect(await send(owner, `profiles/${code}`)).toEqual([200, text]);
  // The owner's own import does not count.
  expect(await env.DB.prepare("select imports from profile where code = ?").bind(code).first("imports")).toBe(1);
  expect(await send(owner, "profiles", draft("private", "Zuk", `${text}x`))).toEqual([413, ""]);
  const huge = new Request(`${SITE}/api/profiles`, { method: "POST", headers: { ...owner.game, "content-length": "50000000" }, body: draft() });
  expect([(await answer(huge)).status, huge.bodyUsed]).toEqual([413, false]);
  expect(await send(friend, "profiles/AAAAAAAA")).toEqual([404, ""]);
});

test("what is not a profile is refused", async () => {
  const someone = await player("5");
  for (const body of ["", draft("everyone"), draft("private", ""), draft("private", "Zuk", "hello"), draft().replace("340", "<b>")]) {
    expect(await send(someone, "profiles", body)).toEqual([400, ""]);
  }
});

test("only its owner can update a profile, see its listing or stop sharing it", async () => {
  const [owner, other] = [await player("6"), await player("7")];
  const { code } = await share(owner);
  expect(await send(other, `profiles/${code}`, draft("public", "Mine now"))).toEqual([403, ""]);
  expect(await send(other, `profiles/${code}/listing`)).toEqual([403, ""]);
  expect(await send(other, `profiles/${code}/stop`, "")).toEqual([403, ""]);
  expect(await send(owner, `profiles/${code}`, draft("private", "Zuk", "RuneUI:2:{1}"))).toEqual([200, `${code} private`]);
  expect(await send(other, `profiles/${code}`)).toEqual([200, "RuneUI:2:{1}"]);
  expect(await send(owner, `profiles/${code}/stop`, "")).toEqual([200, ""]);
  expect(await send(owner, `profiles/${code}/listing`)).toEqual([404, ""]);
});

test("a player shares at most 50 profiles, and as often as the limit allows", async () => {
  const someone = await player("8");
  for (let i = 0; i < 50; i++) await share(someone);
  expect(await send(someone, "profiles", draft())).toEqual([409, ""]);
  env.REQUESTS.limit.mockResolvedValueOnce({ success: false });
  expect(await send(someone, "key")).toEqual([429, ""]);
});

test("a public profile is listed once approved, stays listed through updates, and waits again after it was taken off", async () => {
  const [admin, owner] = [await adminOf(await player("1")), await player("9")];
  const { code, listing } = await share(owner, draft("public", "Croesus"));
  expect([listing, await names(), await listedText(code)]).toEqual(["waiting", [], null]);
  await admin?.actions.approve(code);
  expect([await names("SOLO"), await names("nothing"), await listedText(code)]).toEqual([["Croesus"], [], "RuneUI:2:{}"]);
  expect(await send(owner, `profiles/${code}`, draft("public", "Croesus 2"))).toEqual([200, `${code} public`]);
  expect(await send(owner, `profiles/${code}`, draft("private", "Croesus 2"))).toEqual([200, `${code} private`]);
  expect([await names(), await listedText(code)]).toEqual([[], null]);
  expect(await send(owner, `profiles/${code}`, draft("public", "Croesus 2"))).toEqual([200, `${code} public`]);
  await admin?.actions.takeOff(code);
  expect(await names()).toEqual([]);
  expect(await send(owner, `profiles/${code}/listing`)).toEqual([200, `${code} off`]);
  expect(await send(owner, `profiles/${code}`, draft("public", "Croesus 2"))).toEqual([200, `${code} waiting`]);
});

test("a blocked player's keys stop, their profiles leave the list, and a new account of theirs gets no key", async () => {
  const [admin, spammer] = [await adminOf(await player("1")), await player("10", "sample_spammer")];
  const { code } = await share(spammer, draft("public", "Best site"));
  await admin?.actions.approve(code);
  await admin?.actions.block("10");
  expect([await names(), (await send(spammer, "key"))[0]]).toEqual([[], 401]);
  await env.DB.prepare("delete from user where discordId = '10'").run();
  expect((await player("10")).key).toBeUndefined();
  expect(await admin?.blocked()).toMatchObject([{ discordId: "10" }]);
  await admin?.actions.unblock("10");
  expect((await player("10")).key).toBeDefined();
});

test("the admin finds profiles by name, player or code, and nobody else can", async () => {
  const [admin, owner] = [await adminOf(await player("1")), await player("11", "sample_healer")];
  const { code } = await share(owner, draft("public", "Tiny 4K"));
  for (const search of ["tiny", "HEALER", `${code.slice(0, 4)}-${code.slice(4)}`]) {
    expect(await admin?.profiles(null, search)).toMatchObject([{ code, player: "sample_healer", discordId: "11", listing: "waiting" }]);
  }
  await admin?.actions.delete(code);
  expect(await admin?.profiles(null, "tiny")).toEqual([]);
  expect([await adminOf(owner), await adminOf({ headers: { cookie: "" } })]).toEqual([undefined, undefined]);
});
