import { expect, test } from "vitest";
import changelog from "../../../CHANGELOG.md?raw";
import { mergePost, releasePost } from "./announcement";

const NOTES = "The next release is 2.0.0.\n\n## New for players\n\n- Profiles. Keep several. Share one.\n";

test("a release's post has the biggest changes, counts the rest, and fits one Discord message", () => {
  const { content } = releasePost(changelog);
  expect(content).toMatch(/^# RuneUI [\d.]+ is out\n## ✨ New\n- \*\*/);
  expect(content).toMatch(/- And \d+ more in the \[changelog\]/);
  expect(content.length).toBeLessThanOrEqual(2000);
});

test("a merge's post has only the entries and sentences it added, under the pull request's title", () => {
  const after = `${NOTES.replace("Share one.", "Share one. Drag them into order.")}- Window size, a slider beside the X of the options.\n\n## Fixed\n\n- The meter opens. It did not.\n`;
  expect(mergePost("Size the window (#58)\n\nBody", NOTES, after)?.content).toBe(
    [
      "# Size the window",
      "## ✨ New",
      "- Drag them into order.",
      "- Window size, a slider beside the X of the options.",
      "## 🔧 Fixed",
      "- **The meter opens.** It did not. [More](<https://runeui.com/changelog/#the-meter-opens>)",
      "## 🔄 Get it now",
      "This is on `main` and will be in 2.0.0. If you cloned `main`, run `git pull` in your `runeui` folder, then `prl runeui` in the console.",
    ].join("\n"),
  );
});

test("a merge that only rewords an entry posts nothing", () => {
  expect(mergePost("Reword", NOTES, NOTES.replace("Share one", "Share any"))).toBeNull();
});
