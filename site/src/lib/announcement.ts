/** The posts for the Discord changelog channel, within Discord's limit for one message. */
import { additions, firstSentence, headlines, isHeadline, nextVersion, parse, type Entry, type Section } from "./changelog.ts";
import { LATEST } from "./links.ts";

const LIMIT = 2000;
const PAGE = "https://runeui.com/changelog/";
const HEADINGS: Record<string, string> = { "New for players": "✨ New", Fixed: "🔧 Fixed" };

function bullet({ id, title, body }: Entry) {
  if (!body) return `- ${title}.`;
  const short = isHeadline(title) ? `**${title}.** ${firstSentence(body)}` : `${title}.`;
  return `- ${short} [More](<${PAGE}#${id}>)`;
}

/** A post under title, with as many of the sections' entries as fit, how many of total it leaves out, and how to get it. */
function post(title: string, sections: Section[], total: number, getIt: string) {
  const bullets = sections.flatMap(({ title, entries }) =>
    entries.map((entry, i) => (i === 0 ? `## ${HEADINGS[title] ?? title}\n` : "") + bullet(entry)),
  );
  const write = (shown: string[]) => {
    const more = total - shown.length;
    return [`# ${title}`, ...shown, ...(more > 0 ? [`- And ${more} more in the [changelog](<${PAGE}>)`] : []), "## 🔄 Get it now", getIt].join("\n");
  };
  while (write(bullets).length > LIMIT) bullets.pop();
  return { content: write(bullets), allowed_mentions: { parse: [] } };
}

const count = (sections: Section[]) => sections.reduce((sum, { entries }) => sum + entries.length, 0);

/** The post for a release of the version changelog is about. */
export function releasePost(changelog: string) {
  const version = nextVersion(changelog);
  const sections = parse(changelog);
  const main = sections.slice(0, 1).map((section) => ({ ...section, entries: headlines(section) }));
  return post(
    `RuneUI ${version} is out`,
    main,
    count(sections),
    `Download it from the [latest release](<${LATEST}>). To update, delete the files in your \`runeui\` folder, extract the new zip there, then run \`prl runeui\` in the console.`,
  );
}

/** The post for a merge into main that turned the changelog before into after, or null when it adds nothing to it. */
export function mergePost(subject: string, before: string, after: string) {
  const added = additions(before, after);
  if (count(added) === 0) return null;
  return post(
    subject.split("\n")[0]!.replace(/ \(#\d+\)$/, ""),
    added,
    count(added),
    `This is on \`main\` and will be in ${nextVersion(after)}. If you cloned \`main\`, run \`git pull\` in your \`runeui\` folder, then \`prl runeui\` in the console.`,
  );
}
