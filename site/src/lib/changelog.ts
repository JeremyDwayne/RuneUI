/** Reads the repository's CHANGELOG.md, so the site never holds a copy of it. */
export type Entry = { id: string; title: string; body: string };
export type Section = { title: string; entries: Entry[] };

/** Written for Jagex's review, and not shown on the site. */
const FOR_MODERATORS = "What moderators may want to know";

/** A bullet's first sentence is its title, and the rest its body. */
function entry(bullet: string): Entry {
  const [, title = bullet, body = ""] = /^(.+?[.?!])(?:\s+(.*))?$/.exec(bullet) ?? [];
  const id = title.toLowerCase().replace(/[^a-z0-9]+/g, "-").split("-").filter(Boolean).slice(0, 6).join("-");
  return { id, title: title.replace(/\.$/, ""), body };
}

/** The changelog's sections for players, each with its bullets. */
export function parse(markdown: string): Section[] {
  return markdown
    .split(/^## /m)
    .slice(1)
    .map((part) => {
      const [title = "", ...lines] = part.split("\n");
      return { title: title.trim(), entries: lines.filter((line) => line.startsWith("- ")).map((line) => entry(line.slice(2).trim())) };
    })
    .filter(({ title }) => title !== FOR_MODERATORS);
}

/** Whether an entry opens with a short name, such as Profiles, which reads as a headline on its own. */
export const isHeadline = (title: string) => title.length <= 30;

/** The entries for a short list: the headlines with the most to say. */
export const headlines = ({ entries }: Section) =>
  entries
    .filter(({ title }) => isHeadline(title))
    .sort((a, b) => b.body.length - a.body.length)
    .slice(0, 7);

/** A text's first sentence. */
export const firstSentence = (text: string) => /^.+?[.?!](?=\s|$)/.exec(text)?.[0] ?? text;

/** The version CHANGELOG.md says it is about. */
export function nextVersion(markdown: string) {
  const version = /The next release is (\d[\d.]*\d)/.exec(markdown)?.[1];
  if (version === undefined) throw new Error('CHANGELOG.md does not say "The next release is" and its version.');
  return version;
}

const sentences = (text: string) => text.split(/(?<=[.?!])\s+/);

/** What after says that before did not: each new entry, and the new sentences of an entry that grew. */
export function additions(before: string, after: string): Section[] {
  const known = new Map(parse(before).flatMap(({ entries }) => entries.map(({ id, body }) => [id, sentences(body)])));
  const added = (now: Entry) => {
    const old = known.get(now.id);
    if (old === undefined) return [now];
    const body = sentences(now.body);
    return body.length > old.length ? [{ ...entry(body.filter((sentence) => !old.includes(sentence)).join(" ")), id: now.id }] : [];
  };
  return parse(after).map((section) => ({ ...section, entries: section.entries.flatMap(added) }));
}
