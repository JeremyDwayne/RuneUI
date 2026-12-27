/** The parts worth a name in the picture of a layout. The rest are drawn without one. */
const NAMES = new Map([
  ["player", "You"],
  ["target", "Target"],
  ["boss", "Boss"],
  ["party", "Party"],
  ["meter", "Meter"],
  ["major", "Major"],
  ["rotation", "Rotation"],
  ["utility", "Utility"],
  ["combatBuffs", "Buffs"],
  ["upkeepBuffs", "Upkeep"],
  ["playerDebuffs", "Debuffs"],
  ["targetDebuffs", "Debuffs"],
]);

/**
 * The boxes a shared profile's parts are drawn as. `layout` is where they sit on its player's screen: `name x y w h;` for
 * each, in thousandths of the screen.
 */
export const readLayout = (layout: string) =>
  layout
    .split(";")
    .filter(Boolean)
    .map((part) => {
      const [id = "", ...place] = part.split(" ");
      const [left = 0, top = 0, width = 0, height = 0] = place.map((n) => Number(n) / 10);
      const label = NAMES.get(id) ?? "";
      return { style: `left:${left}%;top:${top}%;width:${width}%;height:${height}%`, label: height >= 4 && width >= label.length * 1.5 ? label : "" };
    });
