/** Draws one part of the HUD on its own, for the pictures on the landing page and in the guide. Each is still. */
import { ROTATION, type AbilityId } from "./abilities";
import { openingFight } from "./fight";
import {
  abilityTile, damageMeter, nameplate, partyFrames, playerFrame, resourceBars, targetFrame, upkeepRow, type Brush,
} from "./hud";
import { loadIcons } from "./icons";

const KEYS = "QWERTASDF";
const row = (b: Brush, ids: AbilityId[], x: number, y: number, size: number, keys = KEYS) =>
  ids.forEach((id, i) => abilityTile(b, { id, key: keys.charAt(i), x: x + i * (size + 2), y, size }));

const PICTURES = {
  cooldowns: {
    w: 376,
    h: 124,
    draw(b: Brush) {
      row(b, ROTATION.magic, 0, 0, 40);
      row(b, ROTATION.ranged, 0, 42, 40);
      row(b, ROTATION.melee, 0, 84, 40);
    },
  },
  rotation: { w: 376, h: 40, draw: (b: Brush) => row(b, ROTATION.necromancy, 0, 0, 40) },
  resources: { w: 376, h: 66, draw: (b: Brush) => resourceBars(b, 0, 0, 376) },
  frames: {
    w: 450,
    h: 40,
    draw(b: Brush) {
      playerFrame(b, 0, 0, 220, 40);
      targetFrame(b, 230, 0, 220, 40);
    },
  },
  upkeep: { w: 126, h: 30, draw: (b: Brush) => void upkeepRow(b, "Z", 0, 0) },
  nameplate: { w: 190, h: 53, draw: (b: Brush) => nameplate(b, 95, 0) },
  party: { w: 154, h: 233, draw: (b: Brush) => partyFrames(b, 42, 0) },
  meter: { w: 212, h: 171, draw: (b: Brush) => damageMeter(b, 0, 0) },
};
export type Picture = keyof typeof PICTURES;
/** The size to give each picture's canvas, so the page keeps its place before it is drawn. */
export const SIZES: Record<Picture, { w: number; h: number }> = PICTURES;

export async function drawPictures(canvases: Iterable<HTMLCanvasElement>) {
  const icon = await loadIcons();
  const fight = openingFight();
  for (const canvas of canvases) {
    const { w, h, draw } = PICTURES[canvas.dataset["picture"] as Picture];
    const ctx = canvas.getContext("2d");
    if (ctx === null) continue;
    const scale = Math.max(2, Math.round((canvas.clientWidth / w) * devicePixelRatio));
    Object.assign(canvas, { width: w * scale, height: h * scale });
    ctx.scale(scale, scale);
    draw({ ctx, icon, fight, pressed: null });
  }
}
