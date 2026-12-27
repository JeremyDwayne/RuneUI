/** The text of a public profile, which Copy text on the list copies. */
import type { APIRoute } from "astro";
import { listedText, readCode } from "../../server/profiles";

export const prerender = false;
export const GET: APIRoute = async ({ params }) => {
  const text = await listedText(readCode(params["code"] ?? ""));
  return new Response(text, { status: text === null ? 404 : 200, headers: { "content-type": "text/plain; charset=utf-8" } });
};
