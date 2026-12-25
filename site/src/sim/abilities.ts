/** The abilities the simulator can cast. Costs, cooldowns, hits and durations are the game's, from the RuneScape Wiki. */

export const STYLES = ["necromancy", "magic", "ranged", "melee"] as const;
export type Style = (typeof STYLES)[number];

export type Ability = {
  name: string;
  /** Adrenaline gained, or spent when negative. */
  adrenaline: number;
  /** Seconds until it can be cast again. */
  cooldown?: number;
  /** How many casts it holds. */
  charges?: number;
  /** Percent of the weapon's damage, over all of its hits. */
  damage?: number;
  hits?: number;
  /** Seconds it is held for, with its hits spread over them. */
  channel?: number;
  /** Seconds its hits are spread over once it lands. */
  over?: number;
  /** The timer it leaves on the target, for as many seconds. */
  debuff?: { name: string; lasts: number };
  /** Seconds its effect on you runs, shown on its icon. */
  effect?: number;
  /** What every hit is multiplied by while its effect or debuff runs. */
  boost?: number;
  /** Stacks gained, or spent when negative. */
  souls?: number;
  necrosis?: number;
  bloodlust?: number;
  /** Cast without starting the global cooldown. */
  instant?: boolean;
};

const ability = <const T extends Record<string, Ability>>(all: T): Record<keyof T, Ability> => all;

export const ABILITIES = ability({
  touchOfDeath: { name: "Touch of Death", adrenaline: 9, cooldown: 14.4, damage: 100, necrosis: 4 },
  soulSap: { name: "Soul Sap", adrenaline: 9, cooldown: 5.4, damage: 100, souls: 1 },
  necromancyBasic: { name: "Basic Attack", adrenaline: 9, damage: 100 },
  bloat: { name: "Bloat", adrenaline: -20, damage: 525, hits: 10, over: 21, debuff: { name: "Bloat", lasts: 21 } },
  volleyOfSouls: { name: "Volley of Souls", adrenaline: 0, damage: 150 },
  fingerOfDeath: { name: "Finger of Death", adrenaline: -60, damage: 300 },
  soulStrike: { name: "Soul Strike", adrenaline: 0, damage: 150, souls: -1, debuff: { name: "Stunned", lasts: 3 } },
  spectralScythe: { name: "Spectral Scythe", adrenaline: -10, cooldown: 15, damage: 80 },
  bloodSiphon: { name: "Blood Siphon", adrenaline: 0, cooldown: 45, damage: 300, hits: 4, channel: 5.4 },
  invokeDeath: { name: "Invoke Death", adrenaline: 0, cooldown: 3.6, effect: 12 },
  livingDeath: { name: "Living Death", adrenaline: -100, cooldown: 90, effect: 30 },
  splitSoul: { name: "Split Soul", adrenaline: 0, cooldown: 60, effect: 20.4 },
  deathSkulls: { name: "Death Skulls", adrenaline: -60, cooldown: 60, damage: 750, hits: 4 },
  threadsOfFate: { name: "Threads of Fate", adrenaline: 0, cooldown: 45, effect: 6.6 },

  concentratedBlast: { name: "Greater Concentrated Blast", adrenaline: 9, cooldown: 5.4, damage: 146, hits: 3, channel: 1.8 },
  dragonBreath: { name: "Dragon Breath", adrenaline: 9, cooldown: 7.2, damage: 120 },
  magicBasic: { name: "Basic Attack", adrenaline: 9, damage: 100 },
  combust: { name: "Combust", adrenaline: 9, cooldown: 18, damage: 300, hits: 10, over: 18, debuff: { name: "Combust", lasts: 18 } },
  sonicWave: { name: "Greater Sonic Wave", adrenaline: 9, cooldown: 15, damage: 125, effect: 9 },
  wildMagic: { name: "Wild Magic", adrenaline: -25, cooldown: 5.4, damage: 319, hits: 2 },
  asphyxiate: { name: "Asphyxiate", adrenaline: -25, cooldown: 20.4, damage: 520, hits: 4, channel: 4.2 },
  magmaTempest: { name: "Magma Tempest", adrenaline: -20, cooldown: 21, damage: 320, hits: 8, over: 9.6, debuff: { name: "Magma Tempest", lasts: 9.6 } },
  chain: { name: "Greater Chain", adrenaline: 9, cooldown: 10.2, damage: 90 },
  sunshine: { name: "Greater Sunshine", adrenaline: -100, cooldown: 60, damage: 315, hits: 7, over: 14, effect: 37.8, boost: 1.5 },
  tsunami: { name: "Tsunami", adrenaline: -100, cooldown: 60, damage: 250, effect: 30 },
  omnipower: { name: "Omnipower", adrenaline: -60, cooldown: 30, damage: 540, hits: 4 },
  runicCharge: { name: "Runic Charge", adrenaline: 0, cooldown: 30, effect: 15, instant: true },
  smokeTendrils: { name: "Smoke Tendrils", adrenaline: 0, cooldown: 45, damage: 472, hits: 4, channel: 4.2 },

  piercingShot: { name: "Piercing Shot", adrenaline: 9, cooldown: 3, damage: 100, hits: 2 },
  rangedBasic: { name: "Basic Attack", adrenaline: 9, damage: 100 },
  ricochet: { name: "Greater Ricochet", adrenaline: 9, cooldown: 10.2, damage: 80 },
  galeshot: { name: "Galeshot", adrenaline: 9, cooldown: 20.4, damage: 100, effect: 6, boost: 1.2 },
  rapidFire: { name: "Rapid Fire", adrenaline: -25, cooldown: 20.4, damage: 640, hits: 8, channel: 4.8 },
  snapShot: { name: "Snap Shot", adrenaline: -25, damage: 290, hits: 2 },
  snipe: { name: "Snipe", adrenaline: 0, cooldown: 60, damage: 330, channel: 1.8 },
  corruptionShot: { name: "Corruption Shot", adrenaline: -20, cooldown: 15, damage: 300, hits: 5, over: 6, debuff: { name: "Corruption", lasts: 6 } },
  bombardment: { name: "Bombardment", adrenaline: -25, damage: 240 },
  deathsSwiftness: { name: "Death's Swiftness", adrenaline: -100, cooldown: 60, effect: 30, boost: 1.5 },
  imbueShadows: { name: "Imbue: Shadows", adrenaline: -40, cooldown: 60, effect: 30 },
  deadshot: { name: "Deadshot", adrenaline: -60, cooldown: 30, damage: 460, hits: 4 },
  shadowTendrils: { name: "Shadow Tendrils", adrenaline: 0, cooldown: 45, damage: 330 },

  rend: { name: "Rend", adrenaline: 9, cooldown: 10.2, damage: 150, bloodlust: 1 },
  adaptiveStrike: { name: "Adaptive Strike", adrenaline: 12, cooldown: 5.4, damage: 130, bloodlust: 1 },
  meleeBasic: { name: "Basic Attack", adrenaline: 9, damage: 120, bloodlust: 1 },
  punish: { name: "Punish", adrenaline: 9, cooldown: 24, damage: 120, bloodlust: 1 },
  fury: { name: "Greater Fury", adrenaline: 9, cooldown: 15, damage: 130, bloodlust: 1 },
  dismember: { name: "Dismember", adrenaline: 0, cooldown: 24, damage: 240, hits: 5, over: 9, debuff: { name: "Dismember", lasts: 9 } },
  assault: { name: "Assault", adrenaline: -25, cooldown: 6, damage: 560, hits: 4, channel: 4.2 },
  hurricane: { name: "Hurricane", adrenaline: -25, cooldown: 20.4, damage: 320, hits: 2 },
  meteorStrike: { name: "Meteor Strike", adrenaline: -60, cooldown: 60, damage: 235, effect: 30 },
  berserk: { name: "Berserk", adrenaline: -100, cooldown: 60, effect: 19.8, boost: 1.75, bloodlust: 4 },
  overpower: { name: "Overpower", adrenaline: -60, cooldown: 30, damage: 545 },
  chaosRoar: { name: "Chaos Roar", adrenaline: 9, cooldown: 60, damage: 110, effect: 7.2, bloodlust: 1 },

  weaponSpecial: { name: "Weapon Special Attack", adrenaline: -30, cooldown: 60, damage: 400, effect: 30 },
  essenceOfFinality: { name: "Essence of Finality", adrenaline: -25, cooldown: 30, damage: 300 },

  undeadArmy: { name: "Conjure Undead Army", adrenaline: 0, damage: 1000, hits: 24, over: 60, effect: 60 },
  vengefulGhost: { name: "Conjure Vengeful Ghost", adrenaline: 0, damage: 280, hits: 20, over: 60, effect: 60 },
  skeletonWarrior: { name: "Conjure Skeleton Warrior", adrenaline: 0, damage: 640, hits: 20, over: 60, effect: 60 },

  dive: { name: "Dive", adrenaline: 0, cooldown: 20.4, instant: true },
  surge: { name: "Surge", adrenaline: 0, cooldown: 20.4, charges: 2, instant: true },
  escape: { name: "Escape", adrenaline: 0, cooldown: 20.4, charges: 2, instant: true },
  vulnerabilityBomb: { name: "Vulnerability bomb", adrenaline: 0, instant: true, boost: 1.1, debuff: { name: "Vulnerability", lasts: 60 } },
  overload: { name: "Elder overload", adrenaline: 0, instant: true, effect: 360 },

  anticipation: { name: "Anticipation", adrenaline: 9, cooldown: 24.6, effect: 10.2 },
  freedom: { name: "Freedom", adrenaline: 9, cooldown: 30, effect: 6 },
  debilitate: { name: "Debilitate", adrenaline: -15, cooldown: 30, effect: 7.8 },
  devotion: { name: "Devotion", adrenaline: -15, cooldown: 60, effect: 9.6 },
  naturalInstinct: { name: "Natural Instinct", adrenaline: -100, cooldown: 120, effect: 20.4 },
  resonance: { name: "Resonance", adrenaline: 9, cooldown: 30, effect: 6 },
  divert: { name: "Divert", adrenaline: 9, cooldown: 30, effect: 6 },
  reflect: { name: "Reflect", adrenaline: -15, cooldown: 30, effect: 9.6 },
  barricade: { name: "Barricade", adrenaline: -100, cooldown: 60, effect: 10.2 },
  immortality: { name: "Immortality", adrenaline: -100, cooldown: 120, effect: 30 },
});
export type AbilityId = keyof typeof ABILITIES;

/** What each weapon's bars hold, in the order RuneUI starts them with. */
const MAJOR: Record<Style, AbilityId[]> = {
  necromancy: ["invokeDeath", "livingDeath", "splitSoul", "deathSkulls", "threadsOfFate", "weaponSpecial", "essenceOfFinality"],
  magic: ["runicCharge", "sunshine", "tsunami", "omnipower", "smokeTendrils", "weaponSpecial", "essenceOfFinality"],
  ranged: ["deathsSwiftness", "imbueShadows", "deadshot", "shadowTendrils", "weaponSpecial", "essenceOfFinality"],
  melee: ["meteorStrike", "berserk", "overpower", "chaosRoar", "weaponSpecial", "essenceOfFinality"],
};
export const ROTATION: Record<Style, AbilityId[]> = {
  necromancy: ["touchOfDeath", "soulSap", "necromancyBasic", "bloat", "volleyOfSouls", "fingerOfDeath", "soulStrike", "spectralScythe", "bloodSiphon"],
  magic: ["concentratedBlast", "dragonBreath", "magicBasic", "combust", "sonicWave", "wildMagic", "asphyxiate", "magmaTempest", "chain"],
  ranged: ["piercingShot", "rangedBasic", "ricochet", "galeshot", "rapidFire", "snapShot", "snipe", "corruptionShot", "bombardment"],
  melee: ["rend", "adaptiveStrike", "meleeBasic", "punish", "fury", "dismember", "assault", "hurricane"],
};
const CONJURES: AbilityId[] = ["undeadArmy", "vengefulGhost", "skeletonWarrior"];
const UTILITY: AbilityId[] = ["dive", "surge", "escape", "vulnerabilityBomb"];
const DEFENSIVES: AbilityId[] = [
  "freedom", "anticipation", "devotion", "resonance", "reflect", "divert", "naturalInstinct", "debilitate", "barricade", "immortality",
];

/** The style whose bars hold id, or null for what every style shares. */
export function styleOf(id: AbilityId): Style | null {
  if (CONJURES.includes(id)) return "necromancy";
  const styles = STYLES.filter((style) => ROTATION[style].includes(id) || MAJOR[style].includes(id));
  return styles.length === 1 ? styles[0]! : null;
}

/** The abilities on each bar and the key of each, for the weapon held. */
export function bars(style: Style) {
  const row = (ids: AbilityId[], keys: string) => ids.map((id, i) => ({ id, key: keys.charAt(i) }));
  return {
    major: row(MAJOR[style], "1234567"),
    rotation: row(ROTATION[style], "QWERTASDF"),
    conjures: row(style === "necromancy" ? CONJURES : [], "GHJ"),
    utility: row(UTILITY, "XCVB"),
    defensives: row(DEFENSIVES, "890-=[];'/"),
    upkeep: row(["overload"], "Z"),
  };
}
