/** The fight behind the simulator. Pure: time only moves through advance, and chance comes from the random it is given. */
import { ABILITIES, type AbilityId, type Style } from "./abilities";

export const GLOBAL_COOLDOWN = 1.8;
export const MOST = { souls: 5, necrosis: 12, bloodlust: 8 };
/** Seconds a hit takes to reach the target. */
export const TRAVEL = 0.4;
const TARGET_LIFE = 160_000;
const WEAPON = 2_300;
/** The enemy hits this often, and stops when nothing has hit it for CALM seconds. */
const ENEMY_TURN = 2.4;
const CALM = 6;
const RESPAWN = 2.4;

export type Span = { from: number; until: number };
type Hit = { kind: "hit"; id: AbilityId; amount: number; critical: boolean };
export type FightEvent = Hit | { kind: "cast"; id: AbilityId } | { kind: "down" } | { kind: "up" };
type Member = { name: string; tag?: string; leader?: boolean; far?: boolean; most: number; health: number };

const YOU = 1;
const clamp = (n: number, low: number, high: number) => Math.min(high, Math.max(low, n));

export function createFight(random: () => number) {
  const state = {
    now: 0,
    style: "necromancy" as Style,
    adrenaline: 60,
    souls: 0,
    necrosis: 0,
    bloodlust: 0,
    prayer: 0.64,
    /** The global cooldown, and what is cast when it and the channel end. */
    global: { from: 0, until: 0 } as Span,
    queued: null as AbilityId | null,
    channel: null as (Span & { id: AbilityId; hits: number[] }) | null,
    effects: new Map<AbilityId, Span>(),
    debuffs: new Map<AbilityId, Span>(),
    target: { health: TARGET_LIFE, most: TARGET_LIFE, down: false },
    /** Damage dealt, and uses of each ability, since the fight began. */
    damage: 0,
    casts: new Map<AbilityId, number>(),
    began: 0,
    lastHit: -Infinity,
    party: [
      { name: "Mirelle", tag: "BT", leader: true, most: 12_400, health: 0.93 },
      { name: "You", most: 12_242, health: 0.85 },
      { name: "Brunt", tag: "Bomb", most: 11_800, health: 0.42 },
      { name: "Tamsin", tag: "TL5", most: 10_900, health: 0.78 },
      { name: "Corvale", far: true, most: 9_900, health: 1 },
    ] as Member[],
  };
  const cooling = new Map<AbilityId, Span[]>();
  /** What is still to happen, until "channel" timers end with their channel, or all but "effect" ones with the fight. */
  let timers: { at: number; run: () => void; until: "channel" | "fight" | "effect" }[] = [];
  let events: FightEvent[] = [];
  let fighting = false;

  const after = (seconds: number, run: () => void, until: (typeof timers)[number]["until"] = "fight") =>
    timers.push({ at: state.now + seconds, run, until });
  const span = (seconds: number): Span => ({ from: state.now, until: state.now + seconds });
  const running = (timed?: Span) => timed !== undefined && timed.until > state.now;
  const effect = (id: AbilityId) => running(state.effects.get(id));
  /** Uses up the effect id, and gives times, or 1 while it is not running. */
  const spend = (id: AbilityId, times: number) => (effect(id) && state.effects.delete(id) ? times : 1);
  const gain = (percent: number) => (state.adrenaline = clamp(state.adrenaline + percent, 0, 100));

  /** Adrenaline id gains or, below zero, costs now. Necrosis pays for Finger of Death. */
  function adrenaline(id: AbilityId) {
    const base = ABILITIES[id].adrenaline;
    return id === "fingerOfDeath" ? base + 10 * Math.min(6, state.necrosis) : base;
  }

  const spent = (id: AbilityId) => (cooling.get(id) ?? []).filter(running);

  /** Whether id could be cast, leaving out the global cooldown. */
  function usable(id: AbilityId) {
    const { charges = 1, damage, souls = 0 } = ABILITIES[id];
    return (
      spent(id).length < charges &&
      state.adrenaline + adrenaline(id) >= 0 &&
      state.souls >= (id === "volleyOfSouls" ? 2 : -souls) &&
      !(damage !== undefined && state.target.down)
    );
  }

  function enemyTurn() {
    if (state.now - state.lastHit > CALM) {
      fighting = false;
      for (const member of state.party) member.health = 1;
      return;
    }
    const struck = [Math.floor(random() * 4), Math.floor(random() * 4)];
    state.party.forEach((member, i) => {
      if (member.far) return;
      let hurt = struck.includes(i) ? 0.06 + random() * 0.14 : 0;
      if (i === YOU && hurt > 0) {
        if (effect("resonance")) hurt = -hurt;
        else if (effect("divert")) {
          gain(100 * hurt);
          hurt = 0;
        } else if (effect("barricade")) hurt = 0;
        else if (effect("devotion") || effect("reflect") || effect("debilitate")) hurt /= 2;
        else if (effect("anticipation") || effect("immortality")) hurt *= 0.8;
      }
      member.health = clamp(member.health - hurt + 0.06, 0.12, 1);
    });
    after(ENEMY_TURN, enemyTurn);
  }

  function hit(id: AbilityId, percent: number) {
    if (state.target.down) return;
    let boost = 1;
    for (const timed of [state.effects, state.debuffs]) {
      for (const [key, value] of timed) if (running(value)) boost *= ABILITIES[key].boost ?? 1;
    }
    const critical = random() < 0.2;
    const amount = Math.round((percent / 100) * WEAPON * boost * (0.9 + random() * 0.2) * (critical ? 1.5 : 1));
    if (effect("imbueShadows") && state.style === "ranged") gain(5);
    state.lastHit = state.now;
    state.damage += amount;
    state.target.health = Math.max(0, state.target.health - amount);
    events.push({ kind: "hit", id, amount, critical });
    if (state.target.health === 0) {
      state.target.down = true;
      state.debuffs.clear();
      state.channel = null;
      state.queued = null;
      fighting = false;
      timers = timers.filter(({ until }) => until === "effect");
      events.push({ kind: "down" });
      after(RESPAWN, () => {
        state.target.down = false;
        state.target.health = state.target.most;
        events.push({ kind: "up" });
      });
    }
  }

  function cast(id: AbilityId) {
    const { cooldown, instant, channel, over, debuff, effect: lasts, ...ability } = ABILITIES[id];
    const souls = id === "volleyOfSouls" ? state.souls : 1;
    const { hits = souls } = ability;
    let damage = (ability.damage ?? 0) * souls;
    if (damage > 0 && state.style === "melee") damage *= spend("chaosRoar", 1.75);
    if (id === "dragonBreath") damage *= spend("runicCharge", 2.4);
    if (id === "sonicWave" || id === "concentratedBlast") spend("runicCharge", 1);

    gain(adrenaline(id));
    const necrosis =
      id === "fingerOfDeath" ? -Math.min(6, state.necrosis)
      : id === "necromancyBasic" && effect("livingDeath") ? 2
      : (ability.necrosis ?? 0);
    state.necrosis = clamp(state.necrosis + necrosis, 0, MOST.necrosis);
    state.souls = clamp(state.souls + (id === "volleyOfSouls" ? -state.souls : (ability.souls ?? 0)), 0, MOST.souls);
    state.bloodlust = clamp(state.bloodlust + (id === "assault" ? -4 : (ability.bloodlust ?? 0)), 0, MOST.bloodlust);

    if (!instant) state.global = span(GLOBAL_COOLDOWN);
    if (cooldown !== undefined) {
      const used = spent(id);
      const from = used.at(-1)?.until ?? state.now;
      cooling.set(id, [...used, { from, until: from + cooldown }]);
    }
    if (lasts !== undefined) state.effects.set(id, span(lasts));
    if (id === "meteorStrike") {
      for (let i = 1; i <= 50; i++) after(0.6 * i, () => gain(state.style === "melee" ? 4.5 : 0), "effect");
    }
    // Each hit of Piercing Shot brings Snipe back 2.4 seconds sooner.
    if (id === "piercingShot") for (const snipe of spent("snipe")) snipe.until -= 4.8;

    const spread = channel ?? over ?? 0.15 * hits;
    const times = Array.from({ length: hits }, (_, i) => (channel ? (i + 1) * (spread / hits) : i * (spread / hits)));
    if (channel !== undefined) state.channel = { ...span(channel), id, hits: times };
    if (damage > 0 && !fighting) {
      fighting = true;
      state.began = state.now;
      state.damage = 0;
      state.casts.clear();
      after(ENEMY_TURN, enemyTurn);
    }
    if (fighting) state.casts.set(id, (state.casts.get(id) ?? 0) + 1);
    if (damage > 0) {
      for (const time of times) after(time + TRAVEL, () => hit(id, damage / hits), channel === undefined ? "fight" : "channel");
    }
    if (debuff !== undefined) after(TRAVEL, () => state.debuffs.set(id, span(debuff.lasts)));
    events.push({ kind: "cast", id });
  }

  function castQueued() {
    const id = state.queued;
    if (id === null) return;
    state.queued = null;
    if (usable(id)) cast(id);
  }

  return {
    state: state as Readonly<typeof state>,
    adrenaline,
    usable,

    /** Casts id, or queues it to follow the global cooldown and any channel. */
    press(id: AbilityId) {
      if (!usable(id)) return;
      const busyUntil = Math.max(state.global.until, state.channel?.until ?? 0);
      if (ABILITIES[id].instant || busyUntil <= state.now) return cast(id);
      state.queued = id;
      after(busyUntil - state.now, castQueued);
    },

    /** Changes weapon, which drops what is channelled or queued. */
    wield(style: Style) {
      state.style = style;
      state.queued = null;
      state.channel = null;
      timers = timers.filter(({ until }) => until !== "channel");
    },

    /** Moves time on by seconds. */
    advance(seconds: number) {
      const end = state.now + seconds;
      for (;;) {
        const next = timers.reduce<(typeof timers)[number] | null>((a, b) => (b.at <= end && (!a || b.at < a.at) ? b : a), null);
        if (next === null) break;
        timers = timers.filter((timer) => timer !== next);
        state.now = Math.max(state.now, next.at);
        next.run();
      }
      state.now = end;
      if (!running(state.channel ?? undefined)) state.channel = null;
    },

    /** What has happened since the last call. */
    drain() {
      const out = events;
      events = [];
      return out;
    },

    /** The casts id has left, and its next one's cooldown while it has none. */
    cooldown(id: AbilityId) {
      const used = spent(id);
      const most = ABILITIES[id].charges ?? 1;
      return { left: most - used.length, most, next: used[0] ?? null };
    },

    /** Whether a hit, a cooldown or a debuff is still counting. */
    busy: () => timers.length > 0 || [...state.debuffs.values()].some(running) || [...cooling.keys()].some((id) => spent(id).length > 0),
  };
}
export type Fight = ReturnType<typeof createFight>;

/** A small seeded random, so the first picture of the fight is always the same one. */
function seeded(seed: number) {
  return () => {
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** A fight already under way, for the HUD to show before a key is pressed. */
export function openingFight() {
  const fight = createFight(seeded(26));
  const opening: AbilityId[] = [
    "undeadArmy", "vulnerabilityBomb", "touchOfDeath", "soulSap", "splitSoul", "deathSkulls", "necromancyBasic", "soulSap", "bloat",
    "devotion", "surge", "soulSap", "touchOfDeath", "fingerOfDeath", "necromancyBasic", "soulSap", "bloodSiphon", "weaponSpecial",
  ];
  for (const id of opening) {
    fight.press(id);
    fight.advance(ABILITIES[id].instant ? 0 : GLOBAL_COOLDOWN);
  }
  fight.drain();
  return fight;
}
