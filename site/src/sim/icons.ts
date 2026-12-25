import sheet from "./icons.webp";

/** The icons on icons.webp, SIZE pixels square and ROW to a row, left to right. They are Jagex's, from the RuneScape Wiki. */
const SIZE = 96;
const ROW = 10;
const NAMES = [
  "touchOfDeath", "soulSap", "necromancyBasic", "bloat", "volleyOfSouls", "fingerOfDeath", "soulStrike", "spectralScythe", "bloodSiphon", "invokeDeath",
  "livingDeath", "splitSoul", "deathSkulls", "threadsOfFate", "weaponSpecial", "essenceOfFinality", "undeadArmy", "vengefulGhost", "skeletonWarrior", "concentratedBlast",
  "dragonBreath", "magicBasic", "combust", "sonicWave", "wildMagic", "asphyxiate", "magmaTempest", "chain", "piercingShot", "ricochet",
  "rangedBasic", "snipe", "galeshot", "rapidFire", "snapShot", "corruptionShot", "bombardment", "adaptiveStrike", "rend", "meleeBasic",
  "punish", "fury", "assault", "dismember", "hurricane", "dive", "surge", "escape", "vulnerabilityBomb", "overload",
  "anticipation", "freedom", "debilitate", "devotion", "naturalInstinct", "resonance", "divert", "reflect", "barricade", "immortality",
  "sunshine", "tsunami", "omnipower", "prayerRenewal", "antifire", "darkness", "vulnerability", "haunted", "runicCharge", "smokeTendrils",
  "deathsSwiftness", "imbueShadows", "deadshot", "shadowTendrils", "meteorStrike", "berserk", "overpower", "chaosRoar",
] as const;
export type Icon = (typeof NAMES)[number];

/** Loads the sheet, and gives what draws one icon in a box size wide. */
export async function loadIcons() {
  const image = new Image();
  image.src = sheet.src;
  await image.decode();
  return (ctx: CanvasRenderingContext2D, icon: Icon, x: number, y: number, size: number) => {
    const at = NAMES.indexOf(icon);
    ctx.drawImage(image, (at % ROW) * SIZE, Math.floor(at / ROW) * SIZE, SIZE, SIZE, x, y, size, size);
  };
}
export type DrawIcon = Awaited<ReturnType<typeof loadIcons>>;
