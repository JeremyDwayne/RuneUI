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
 * What is not found is answered 404, and what another player shares 403.
 */
import { env } from "cloudflare:workers";
import { keyOwner } from "./accounts";
import { type Draft, importText, isShared, type Listing, readCode, share, sharedAs, stopSharing, update } from "./profiles";

/** The longest profile, over three times the longest one made to try the limits. */
const LONGEST = 100_000;
/** More bytes than the longest profile can take with its name and layout, at three a character. */
const MOST_BYTES = 400_000;
/** private or public, the name, what it is for and the layout, each on a line of its own, then the profile's text. */
const DRAFT = /^(private|public)\n([^\n]{1,24})\n([^\n]{0,60})\n((?:\w{1,24}(?: -?\d{1,4}){4};){0,80})\n(RuneUI:\d+:[^]+)$/;

const say = (status: number, words = "") => new Response(words, { status, headers: { "content-type": "text/plain; charset=utf-8" } });
const sayShared = ({ code, listing }: { code: string; listing: Listing }) => say(200, `${code} ${listing}`);
/** The answer about a profile that is not the player's own. */
const sayNotTheirs = async (code: string) => say((await isShared(code)) ? 403 : 404);

/** The profile a request holds, or the answer to one that holds none. */
const readDraft = async (request: Request): Promise<Draft | Response> => {
  if (Number(request.headers.get("content-length")) > MOST_BYTES) return say(413);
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
      if (draft instanceof Response) return draft;
      const shared = await share(player.id, draft);
      return shared ? sayShared(shared) : say(409);
    }
    case "GET profiles CODE": {
      const text = await importText(player.id, code);
      return text === undefined ? say(404) : say(200, text);
    }
    case "POST profiles CODE": {
      const draft = await readDraft(request);
      if (draft instanceof Response) return draft;
      const shared = await update(player.id, code, draft);
      return shared ? sayShared(shared) : sayNotTheirs(code);
    }
    case "GET profiles CODE listing": {
      const shared = await sharedAs(player.id, code);
      return shared ? sayShared(shared) : sayNotTheirs(code);
    }
    case "POST profiles CODE stop":
      return (await stopSharing(player.id, code)) ? say(200) : sayNotTheirs(code);
  }
  return say(404);
};
