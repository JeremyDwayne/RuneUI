import changelog from "../../../CHANGELOG.md?raw";
import { nextVersion, parse } from "./changelog";
import { LATEST } from "./links";

const next = nextVersion(changelog);

/** The version of the latest release, which GitHub sends the latest release link on to. */
const latest = await fetch(LATEST, { method: "HEAD" }).then(({ url }) => url.split("/v").at(-1));

/** The notes of versions CHANGELOG.md no longer covers, by path. */
const kept = import.meta.glob<string>("../changelog/*.md", { query: "?raw", import: "default", eager: true });

/** Every version with notes, newest first: the one CHANGELOG.md is about, then those kept in src/changelog. */
export const VERSIONS = [
  { version: next, released: latest === next, sections: parse(changelog) },
  ...Object.entries(kept)
    .map(([path, markdown]) => ({ version: path.slice("../changelog/".length, -".md".length), released: true, sections: parse(markdown) }))
    .sort((a, b) => b.version.localeCompare(a.version, "en", { numeric: true })),
].filter(({ sections }) => sections.some(({ entries }) => entries.length > 0));
