import { LATEST } from "./links.ts";

type Stage = { name: string; where: (version: string) => string; emoji: string; getIt: string };

/** How far a changelog entry's change has got, nearest first. The site and the Discord post say it in the same words, under the title. */
export const STAGES = {
  main: {
    name: "In testing, not released",
    where: (version) => `On the main branch for the RuneScape beta client. It comes out with ${version}.`,
    emoji: "🧪",
    getIt: "If you cloned `main`, run `git pull` in your `runeui` folder, then `prl runeui` in the console.",
  },
  release: {
    name: "Official release",
    where: (version) => `Version ${version}, on GitHub for the RuneScape beta client. It is not in the live game yet.`,
    emoji: "📦",
    getIt: `Download it from the [latest release](<${LATEST}>). To update, delete the files in your \`runeui\` folder, extract the new zip there, then run \`prl runeui\` in the console.`,
  },
  live: {
    name: "Out in the live game",
    where: (version) => `Version ${version}, on mod.io and in the game's Plugin Hub.`,
    emoji: "🎮",
    getIt: "Click the Plugins icon on the game's ribbon, find RuneUI in the Plugin Hub and press Install. Turn it on in the Manage tab.",
  },
} satisfies Record<string, Stage>;

export type StageName = keyof typeof STAGES;
export const STAGE_NAMES = Object.keys(STAGES) as [StageName, ...StageName[]];

/** The furthest stage a version has an entry for, which is where a change that comes out with it is now. */
export const reached = (version: string, entries: { stage: StageName; version: string }[]) =>
  STAGE_NAMES.findLast((stage) => entries.some((entry) => entry.version === version && entry.stage === stage)) ?? "main";
