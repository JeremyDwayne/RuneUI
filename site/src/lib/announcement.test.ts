import { expect, test } from "vitest";
import { announcement } from "./announcement";
import { reached } from "./stages";

const ENTRIES = import.meta.glob<string>("../content/changelog/*.md", { query: "?raw", import: "default", eager: true });

const entry = (stage: string) => `---\ntitle: Size it\ndate: 2026-12-25\nstage: ${stage}\nversion: 2.0.0\n---\n\nToo small?\n\n### New\n\n- A slider\n`;

test("a post has the entry's title, stage, text and how to get it", () => {
  expect(announcement("size", entry("main")).content).toBe(
    [
      "# Size it",
      "🧪 **In testing, not released.** On the main branch for the RuneScape beta client. It comes out with 2.0.0.",
      "",
      "Too small?",
      "",
      "### ✨ New",
      "- A slider",
      "",
      "### 🔄 Get it now",
      "If you cloned `main`, run `git pull` in your `runeui` folder, then `prl runeui` in the console.",
      "[This post on runeui.com](<https://runeui.com/changelog/#size>)",
    ].join("\n"),
  );
});

test("only a release and a live version are called official or out", () => {
  expect(announcement("2.0.0", entry("release")).content).toContain("📦 **Official release.** Version 2.0.0, on GitHub");
  expect(announcement("2.0.0-live", entry("live")).content).toContain("🎮 **Out in the live game.** Version 2.0.0, on mod.io");
  expect(() => announcement("size", entry("beta"))).toThrow("stage");
});

test("a change moves on with the version it comes out with", () => {
  const entries = [{ stage: "main", version: "2.0.0" }, { stage: "release", version: "2.0.0" }, { stage: "main", version: "2.1.0" }] as const;
  expect(reached("2.0.0", [...entries])).toBe("release");
  expect(reached("2.0.0", [...entries, { stage: "live", version: "2.0.0" }])).toBe("live");
  expect(reached("2.1.0", [...entries])).toBe("main");
});

test.each(Object.entries(ENTRIES))("%s fits one Discord message, under New and Fixed alone", (path, markdown) => {
  expect(announcement(path, markdown).content.length).toBeLessThanOrEqual(2000);
  for (const heading of markdown.match(/^#+ .+$/gm) ?? []) expect(["### New", "### Fixed"]).toContain(heading);
});
