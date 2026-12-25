import { expect, test } from "vitest";
import changelog from "../../../CHANGELOG.md?raw";
import { parse } from "./changelog";

test("a bullet's first sentence is its title, and the moderators' part is left out", () => {
  const text = "# Changelog\n\nIntro.\n\n## New for players\n\n- Profiles. Keep several. Share one.\n- One line only.\n\n## What moderators may want to know\n\n- Secret.\n";
  expect(parse(text)).toEqual([
    {
      title: "New for players",
      entries: [
        { id: "profiles", title: "Profiles", body: "Keep several. Share one." },
        { id: "one-line-only", title: "One line only", body: "" },
      ],
    },
  ]);
});

test("every entry of the real changelog has its own link", () => {
  const ids = parse(changelog).flatMap(({ entries }) => entries.map(({ id }) => id));
  expect(ids.length).toBeGreaterThan(0);
  expect(new Set(ids).size).toBe(ids.length);
});
