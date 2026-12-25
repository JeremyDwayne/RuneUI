import { defineCollection } from "astro:content";
import { glob } from "astro/loaders";
import { z } from "astro/zod";
import { STAGE_NAMES } from "./lib/stages";
import { SIZES, type Picture } from "./sim/pictures";

/** The guide's sections, in the order its list shows them. */
export const GROUPS = ["Start here", "Options", "HUD", "Game interface", "Help"] as const;

export const collections = {
  guide: defineCollection({
    loader: glob({ pattern: "*.md", base: "./src/content/guide" }),
    schema: z.object({
      title: z.string(),
      description: z.string(),
      group: z.enum(GROUPS),
      /** Its place in its group. */
      order: z.number(),
      /** The part of the HUD drawn under the title. */
      picture: z.enum(Object.keys(SIZES) as [Picture, ...Picture[]]).optional(),
    }),
  }),
  changelog: defineCollection({
    loader: glob({ pattern: "*.md", base: "./src/content/changelog", generateId: ({ entry }) => entry.replace(/\.md$/, "") }),
    schema: z.object({
      title: z.string(),
      date: z.date(),
      stage: z.enum(STAGE_NAMES),
      /** The version it comes out with, or that is out. */
      version: z.string(),
    }),
  }),
};
