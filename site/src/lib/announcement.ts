/** The Discord post for an entry in src/content/changelog. */
import { STAGE_NAMES, STAGES } from "./stages.ts";

const EMOJI: Record<string, string> = { New: "✨", Fixed: "🔧" };

/** The message for the entry of this id, from its file's text. */
export function announcement(id: string, markdown: string) {
  const [, head = "", body = ""] = /^---\n(.*?)\n---\n(.*)$/s.exec(markdown) ?? [];
  const field = (name: string) => {
    const value = new RegExp(`^${name}: (.+)$`, "m").exec(head)?.[1];
    if (value === undefined) throw new Error(`${id} has no ${name}.`);
    return value;
  };
  const stage = STAGE_NAMES.find((name) => name === field("stage"));
  if (stage === undefined) throw new Error(`${id}'s stage is not one of ${STAGE_NAMES.join(", ")}.`);
  const { name, where, emoji, getIt } = STAGES[stage];
  const content = [
    `# ${field("title")}`,
    `${emoji} **${name}.** ${where(field("version"))}`,
    "",
    body.trim().replace(/^### (.+)$\n*/gm, (_, heading: string) => `### ${EMOJI[heading] ?? "•"} ${heading}\n`),
    "",
    "### 🔄 Get it now",
    getIt,
    `[This post on runeui.com](<https://runeui.com/changelog/#${id}>)`,
  ].join("\n");
  return { content, allowed_mentions: { parse: [] } };
}
