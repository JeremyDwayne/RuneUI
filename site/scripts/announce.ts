/** Prints the Discord post for a changelog entry as JSON, for the workflows to send: node announce.ts <entry.md> */
import { readFileSync } from "node:fs";
import { basename } from "node:path";
import { announcement } from "../src/lib/announcement.ts";

const [path] = process.argv.slice(2);
if (path === undefined) throw new Error("Name the entry's file.");
console.log(JSON.stringify(announcement(basename(path, ".md"), readFileSync(path, "utf8"))));
