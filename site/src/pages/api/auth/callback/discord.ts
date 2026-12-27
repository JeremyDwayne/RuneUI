/** Where Discord sends a player back to. The rest of better-auth's own routes stay closed, as the pages call it directly. */
import type { APIRoute } from "astro";
import { auth } from "../../../../server/auth";

export const prerender = false;
export const GET: APIRoute = ({ request }) => auth.handler(request);
