/**
 * RuneUI's requests from the game, which Connect, Share, Update, Stop sharing and Import send:
 *
 * - `GET /api/key`: whether the key works
 * - `POST /api/profiles`: share a profile, answered with its code and listing
 * - `GET /api/profiles/CODE`: a profile's text, to import
 * - `POST /api/profiles/CODE`: update your own, answered as sharing is
 * - `GET /api/profiles/CODE/listing`: how your own is listed, answered as sharing is
 * - `POST /api/profiles/CODE/stop`: stop sharing your own
 *
 * Each carries `Authorization: Bearer KEY.SECRET`. Requests and answers are plain lines, so RuneUI needs no JSON reader.
 */
import { env } from "cloudflare:workers";
import { keyOwner } from "./accounts";
import { importText, type Draft, type Listing, readCode, share, sharedAs, stopSharing, update } from "./profiles";

/** The longest profile, over three times the longest one made to try the limits. */
const LONGEST = 100_000;
/** private or public, the name, what it is for and the layout, each on a line of its own, then the profile's text. */
const DRAFT = /^(private|public)\n([^\n]{1,24})\n([^\n]{0,60})\n((?:\w{1,24}(?: -?\d{1,4}){4};){0,80})\n(RuneUI:\d+:[^]+)$/;

const say = (status: number, words = "") => new Response(words, { status, headers: { "content-type": "text/plain; charset=utf-8" } });
const sayShared = (shared: { code: string; listing: Listing } | null, otherwise: number) =>
  shared ? say(200, `${shared.code} ${shared.listing}`) : say(otherwise);

/** The profile a request holds, or the answer to one that holds none. */
const readDraft = async (request: Request): Promise<Draft | Response> => {
  const [, listing, name, purpose, layout, text] = (await request.text()).match(DRAFT) ?? [];
  if (!listing || !name || purpose === undefined || layout === undefined || !text) return say(400);
  return text.length > LONGEST ? say(413) : { isPublic: listing === "public", name, purpose, layout, text };
};

export const answer = async (request: Request) => {
  const player = await keyOwner(request.headers.get("authorization")?.replace("Bearer ", "") ?? "");
  if (!player) return say(401);
  if (!(await env.REQUESTS.limit({ key: player.id })).success) return say(429);

  const [, , what, typed = "", action] = new URL(request.url).pathname.split("/");
  const code = readCode(typed);
  switch ([request.method, what, code && "CODE", action].filter(Boolean).join(" ")) {
    case "GET key":
      return say(200);
    case "POST profiles": {
      const draft = await readDraft(request);
      return draft instanceof Response ? draft : sayShared(await share(player.id, draft), 409);
    }
    case "GET profiles CODE": {
      const text = await importText(code);
      return text === undefined ? say(404) : say(200, text);
    }
    case "POST profiles CODE": {
      const draft = await readDraft(request);
      return draft instanceof Response ? draft : sayShared(await update(player.id, code, draft), 404);
    }
    case "GET profiles CODE listing":
      return sayShared(await sharedAs(player.id, code), 404);
    case "POST profiles CODE stop":
      return say((await stopSharing(player.id, code)) ? 200 : 404);
  }
  return say(404);
};
