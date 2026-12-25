import { getCollection, type CollectionEntry } from "astro:content";
import { GROUPS } from "../content.config";

/** The guide's first page, which /guide/ shows. */
const FIRST = "install";

/** Every guide page in reading order. */
export async function guidePages() {
  const place = ({ data }: CollectionEntry<"guide">) => GROUPS.indexOf(data.group) * 100 + data.order;
  return (await getCollection("guide")).sort((a, b) => place(a) - place(b));
}

/** The part of a page's address after /guide/, which the first page has none of. */
export const slugOf = (id: string) => (id === FIRST ? undefined : id);
export const hrefOf = (id: string) => (id === FIRST ? "/guide/" : `/guide/${id}/`);
