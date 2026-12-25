/**
 * Prints a Discord message as JSON, for the workflows to post.
 * node announce.ts                       the release of the version CHANGELOG.md is about
 * node announce.ts <before.md> <commit>  what a merge added to the CHANGELOG.md it had before, or nothing
 */
import { readFileSync } from "node:fs";
import { mergePost, releasePost } from "../src/lib/announcement.ts";

const changelog = readFileSync(new URL("../../CHANGELOG.md", import.meta.url), "utf8");
const [before, commit = ""] = process.argv.slice(2);
const message = before === undefined ? releasePost(changelog) : mergePost(commit, readFileSync(before, "utf8"), changelog);
if (message !== null) console.log(JSON.stringify(message));
