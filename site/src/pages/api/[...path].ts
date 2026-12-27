import type { APIRoute } from "astro";
import { answer } from "../../server/requests";

export const prerender = false;
export const ALL: APIRoute = ({ request }) => answer(request);
