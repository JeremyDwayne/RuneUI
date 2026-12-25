/**
 * RuneUI's HUD drawn on a canvas, in the plugin's own sizes, colours and default places. Every part takes the fight it
 * shows and the place of its top left corner, in the plugin's pixels. The canvas is scaled to fit its box.
 */
import { ABILITIES, styleOf, type AbilityId, type Style } from "./abilities";
import { MOST, type Fight, type Span } from "./fight";
import type { DrawIcon, Icon } from "./icons";

export type Tile = { id: AbilityId; key: string; x: number; y: number; size: number };
export type Brush = { ctx: CanvasRenderingContext2D; icon: DrawIcon; fight: Fight; /** The key held down. */ pressed: string | null };

const COLOUR = {
  life: "#b3160c", target: "#38a02e", prayer: "#7b4fc0", cast: "#2f6fb0", adrenaline: "#ffb000",
  empty: "#111111", track: "#1a1d21", block: "#22262b", souls: "#dfe4ea", necrosis: "#9b59d0", bloodlust: "#c8281c",
  gold: "#f2c66d", goldDark: "#6d5931", chase: "#fff1c4", panel: "#111417", panelEdge: "#5c6570", row: "#2a3238", rowEdge: "#8a94a0", rate: "#ffd24a", anyStyle: "#5c6670",
};
const STYLE_COLOUR: Record<Style, string> = { magic: "#2a5fa8", ranged: "#2f7a33", melee: "#8e2a26", necromancy: "#6b3fa0" };

/** Mixes a "#rrggbb" colour toward white by lighter, or toward black below zero. */
function shade(colour: string, lighter: number) {
  const to = lighter > 0 ? 255 : 0;
  const parts = [1, 3, 5].map((at) => {
    const from = parseInt(colour.slice(at, at + 2), 16);
    return Math.round(from + (to - from) * Math.abs(lighter));
  });
  return `rgb(${parts.join(" ")})`;
}

function rect({ ctx }: Brush, x: number, y: number, w: number, h: number, colour: string | CanvasGradient) {
  ctx.fillStyle = colour;
  ctx.fillRect(x, y, w, h);
}

type Align = "left" | "center" | "right";
export function text({ ctx }: Brush, words: string, x: number, y: number, points: number, align: Align = "left", colour = "#ffffff") {
  ctx.font = `bold ${points}px Verdana, "DejaVu Sans", sans-serif`;
  ctx.textAlign = align;
  if (colour !== "#111316") {
    ctx.fillStyle = "#000000";
    ctx.fillText(words, x + 1, y + 1);
  }
  ctx.fillStyle = colour;
  ctx.fillText(words, x, y);
}

/** Words cut to fit w, with an ellipsis. */
function fitted(b: Brush, words: string, x: number, y: number, points: number, w: number) {
  b.ctx.font = `bold ${points}px Verdana, "DejaVu Sans", sans-serif`;
  let out = words;
  while (b.ctx.measureText(out).width > w) out = `${out.replace(/…$/, "").slice(0, -1)}…`;
  text(b, out, x, y, points);
}

/** A bar in the HUD's top to bottom shading, in a black line, filled to share. */
function bar(b: Brush, x: number, y: number, w: number, h: number, share: number, colour: string, empty = COLOUR.track) {
  rect(b, x, y, w, h, "#000000");
  rect(b, x + 1, y + 1, w - 2, h - 2, empty);
  const fill = b.ctx.createLinearGradient(0, y + 1, 0, y + h - 1);
  fill.addColorStop(0, shade(colour, 0.15));
  fill.addColorStop(1, shade(colour, -0.35));
  rect(b, x + 1, y + 1, (w - 2) * share, h - 2, fill);
}

const short = (n: number) => (n >= 1e6 ? `${(n / 1e6).toFixed(1)}M` : n >= 1e4 ? `${Math.round(n / 1e3)}K` : Math.round(n).toLocaleString("en-US"));
const percent = (share: number) => `${Math.ceil(share * 100)}%`;
/** Seconds as the game writes them. */
const seconds = (n: number) => (n > 60 ? `${Math.round(n / 60)}m` : `${Math.ceil(n)}`);
const left = (b: Brush, span: Span) => Math.max(0, span.until - b.fight.state.now);
const share = (b: Brush, span: Span) => Math.min(1, left(b, span) / (span.until - span.from));

/** Your lifepoints over your prayer. */
export function playerFrame(b: Brush, x: number, y: number, w: number, h: number) {
  const you = b.fight.state.party[1]!;
  bar(b, x, y, w, h - 7, you.health, COLOUR.life, COLOUR.empty);
  bar(b, x, y + h - 8, w, 8, b.fight.state.prayer, COLOUR.prayer, COLOUR.empty);
  text(b, "You", x + 6, y + (h - 7) / 2 + 5, 13);
  text(b, `${Math.round(you.most * you.health).toLocaleString("en-US")} | ${percent(you.health)}`, x + w - 6, y + (h - 7) / 2 + 5, 13, "right");
}

export function targetFrame(b: Brush, x: number, y: number, w: number, h: number) {
  const { health, most } = b.fight.state.target;
  bar(b, x, y, w, h, health / most, COLOUR.target, COLOUR.empty);
  fitted(b, "Training dummy", x + 6, y + h / 2 + 5, 13, w - 100);
  text(b, `${short(health)} | ${percent(health / most)}`, x + w - 6, y + h / 2 + 5, 13, "right");
}

const CELL = { w: 112, h: 45, step: 47 };
const TAG = { BT: { fill: "#ffb000", ink: "#111316" }, other: { fill: "#000000", ink: "#ffffff" } };
/** The party, one cell each: down the screen with role tags at the left, or across in w. */
export function partyFrames(b: Brush, x: number, y: number, across?: number) {
  b.fight.state.party.forEach((member, i) => {
    const w = across === undefined ? CELL.w : across / 5 - 2;
    const cx = across === undefined ? x : x + i * (w + 2.5);
    const cy = across === undefined ? y + i * CELL.step : y;
    b.ctx.globalAlpha = member.far ? 0.45 : 1;
    bar(b, cx, cy, w, CELL.h, member.health, COLOUR.life, COLOUR.empty);
    if (member.health < 0.35) {
      b.ctx.strokeStyle = "#ffffff";
      b.ctx.lineWidth = 1;
      b.ctx.strokeRect(cx + 1.5, cy + 1.5, w - 3, CELL.h - 3);
    }
    text(b, member.name, cx + w / 2, cy + 18, 11, "center");
    text(b, member.far ? "Far" : Math.round(member.most * member.health).toLocaleString("en-US"), cx + w / 2, cy + 36, 11, "center");
    b.ctx.globalAlpha = 1;
    if (member.leader) crown(b, cx + w - 15, cy + CELL.h - 13);
    if (member.tag !== undefined) {
      const { fill, ink } = member.tag === "BT" ? TAG.BT : TAG.other;
      b.ctx.font = 'bold 10px Verdana, "DejaVu Sans", sans-serif';
      const tw = Math.ceil(b.ctx.measureText(member.tag).width) + 6;
      const [tx, ty] = across === undefined ? [cx - tw - 2, cy + 16] : [cx, cy - 11];
      rect(b, tx, ty, tw, 13, member.tag === "BT" ? fill : "#ffffff");
      rect(b, tx + 1, ty + 1, tw - 2, 11, fill);
      text(b, member.tag, tx + tw / 2, ty + 10, 10, "center", ink);
    }
  });
}

function crown({ ctx }: Brush, x: number, y: number) {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(0.5, 0.5);
  ctx.fillStyle = COLOUR.rate;
  ctx.strokeStyle = "#000000";
  const path = new Path2D("M3 18h18l1.5-11-6 5L12 5 7.5 12l-6-5z");
  ctx.fill(path);
  ctx.stroke(path);
  ctx.restore();
}

/** An icon in a black line, and a dark wash over it when dim. */
function iconTile(b: Brush, icon: Icon, x: number, y: number, size: number, dim = 0) {
  rect(b, x, y, size, size, "#000000");
  rect(b, x + 1, y + 1, size - 2, size - 2, "#1a1a1a");
  b.icon(b.ctx, icon, x + 1, y + 1, size - 2);
  if (dim > 0) rect(b, x + 1, y + 1, size - 2, size - 2, `rgb(0 0 0 / ${dim})`);
}

function edge({ ctx }: Brush, x: number, y: number, size: number, colour: string, dash: number[] = []) {
  ctx.strokeStyle = colour;
  ctx.lineWidth = 2;
  ctx.setLineDash(dash);
  ctx.strokeRect(x + 2, y + 2, size - 4, size - 4);
  ctx.setLineDash([]);
}

/** The seconds a running effect's light takes to go round its icon. */
const LIGHT_ROUND = 2.4;

/** A light that runs round an icon, share of the way round now, over length of its edge. */
function light(b: Brush, x: number, y: number, size: number, share: number, length: number) {
  const round = (size - 4) * 4;
  b.ctx.lineDashOffset = -share * round;
  edge(b, x, y, size, COLOUR.chase, [length * round, (1 - length) * round]);
  b.ctx.lineDashOffset = 0;
}

/** One ability: dim with its seconds while it cools, its effect's time in gold, and a gold edge while it is queued. */
export function abilityTile(b: Brush, { id, key, x, y, size }: Tile) {
  const { ctx, fight } = b;
  const { state } = fight;
  const cooldown = fight.cooldown(id);
  const effect = state.effects.get(id) ?? (state.debuffs.get(id) as Span | undefined);
  const lit = effect !== undefined && left(b, effect) > 0;
  const cooling = cooldown.left === 0 && cooldown.next !== null;
  const blocked = !cooling && !lit && !fight.usable(id);
  iconTile(b, id, x, y, size, blocked ? 0.75 : cooling && !lit ? 0.6 : 0);

  const global = state.global;
  if (!cooling && !ABILITIES[id].instant && left(b, global) > 0) {
    ctx.save();
    ctx.beginPath();
    ctx.rect(x + 1, y + 1, size - 2, size - 2);
    ctx.clip();
    ctx.beginPath();
    ctx.moveTo(x + size / 2, y + size / 2);
    ctx.arc(x + size / 2, y + size / 2, size, -Math.PI / 2 + (1 - share(b, global)) * Math.PI * 2, Math.PI * 1.5);
    ctx.fillStyle = "rgb(0 0 0 / 0.55)";
    ctx.fill();
    ctx.restore();
  }

  const most = id === "volleyOfSouls" ? MOST.souls : id === "fingerOfDeath" ? 6 : 0;
  const stacks = id === "volleyOfSouls" ? state.souls : Math.min(most, state.necrosis);
  if (most > 0) {
    rect(b, x + 1, y + 1, size - 2, 5, "#000000");
    rect(b, x + 1, y + 1, ((size - 2) * stacks) / most, 4, stacks === most ? COLOUR.gold : id === "volleyOfSouls" ? COLOUR.souls : COLOUR.necrosis);
  }
  if (cooldown.most > 1) {
    const w = (size - 4) / cooldown.most;
    for (let i = 0; i < cooldown.most; i++) {
      const full = i < cooldown.left ? 1 : i === cooldown.left && cooldown.next ? 1 - share(b, cooldown.next) : 0;
      rect(b, x + 1 + i * (w + 2), y + 1, w, 3, "#5a5a5a");
      rect(b, x + 1 + i * (w + 2), y + 1, w * full, 3, "#ffffff");
    }
  }

  if (state.queued === id) {
    edge(b, x, y, size, COLOUR.gold);
    light(b, x, y, size, (state.now % 0.6) / 0.6, 0.3);
  } else if (lit) {
    edge(b, x, y, size, COLOUR.goldDark);
    for (const half of [0, 0.5]) light(b, x, y, size, (state.now / LIGHT_ROUND + half) % 1, 0.16);
  }

  const large = size >= 38 ? 17 : 13;
  if (lit) text(b, seconds(left(b, effect)), x + size / 2, y + size / 2 + large * 0.36, large, "center", COLOUR.gold);
  else if (cooling) text(b, seconds(left(b, cooldown.next!)), x + size / 2, y + size / 2 + large * 0.36, large, "center");
  if (b.pressed === key) {
    rect(b, x + 1, y + 1, size - 2, size - 2, "rgb(242 198 109 / 0.25)");
    edge(b, x, y, size, COLOUR.gold);
    rect(b, x + 1, y + size - 15, 13, 14, COLOUR.gold);
    text(b, key, x + 3, y + size - 4, 11, "left", "#111316");
  } else text(b, key, x + 3, y + size - 4, 11, "left", blocked ? "#a5a5a5" : "#ffffff");
}

/** What a potion kept up shows: a dashed edge while it is missing, or its time. */
export function upkeepRow(b: Brush, key: string, x: number, y: number): Tile {
  const size = 30;
  const overload = b.fight.state.effects.get("overload");
  const on = overload !== undefined && left(b, overload) > 0;
  iconTile(b, "overload", x, y, size, on ? 0 : 0.35);
  if (on) text(b, seconds(left(b, overload)), x + size / 2, y + 20, 13, "center");
  else edge(b, x, y, size, COLOUR.gold, [4, 3]);
  text(b, key, x + 3, y + size - 4, 10, "left", b.pressed === key ? COLOUR.gold : "#ffffff");
  (["prayerRenewal", "antifire", "darkness"] as const).forEach((icon, i) => {
    iconTile(b, icon, x + 32 * (i + 1), y, size);
    text(b, ["4m", "7m", "9m"][i]!, x + 32 * (i + 1) + size / 2, y + 20, 13, "center");
  });
  return { id: "overload", key, x, y, size };
}

const DEFENSIVE: AbilityId[] = ["anticipation", "freedom", "debilitate", "devotion", "naturalInstinct", "resonance", "divert", "reflect", "barricade", "immortality"];
/** Your running defensives, centred on x. */
export function defensiveBuffs(b: Brush, x: number, y: number) {
  const running = DEFENSIVE.flatMap((id) => {
    const span = b.fight.state.effects.get(id);
    return span && left(b, span) > 0 ? [{ id, span }] : [];
  });
  running.forEach(({ id, span }, i) => {
    const tx = x - (running.length * 38) / 2 + i * 38;
    iconTile(b, id, tx, y, 36);
    text(b, seconds(left(b, span)), tx + 18, y + 24, 15, "center");
  });
}

const DEBUFF_ICON: Partial<Record<AbilityId, Icon>> = { vulnerabilityBomb: "vulnerability", vengefulGhost: "haunted" };
function targetDebuffs(b: Brush) {
  return [...b.fight.state.debuffs].flatMap(([id, span]) =>
    left(b, span) > 0 ? [{ id, span, icon: DEBUFF_ICON[id] ?? id, name: ABILITIES[id].debuff?.name ?? "" }] : [],
  );
}

/** The target's debuffs as timer bars under its frame. */
export function debuffBars(b: Brush, x: number, y: number, w: number) {
  targetDebuffs(b).slice(0, 4).forEach(({ span, icon, name }, i) => {
    const by = y + i * 22;
    iconTile(b, icon, x, by, 20);
    edge(b, x, by, 20, "#ff8a1f");
    rect(b, x + 20, by, w - 20, 20, "#000000");
    rect(b, x + 20, by + 1, (w - 21) * share(b, span), 18, "#2a5fa8");
    fitted(b, name, x + 24, by + 14, 11, w - 60);
    text(b, seconds(left(b, span)), x + w - 4, by + 14, 11, "right");
  });
}

/** The global cooldown's three ticks on the adrenaline bar, the weapon's stacks and the cast bar. Returns its height. */
export function resourceBars(b: Brush, x: number, y: number, w: number) {
  const { state } = b.fight;
  const global = left(b, state.global) > 0 ? (1 - share(b, state.global)) * 3 : null;
  if (global !== null) {
    const each = (w - 4) / 3;
    for (let i = 0; i < 3; i++) {
      rect(b, x + i * (each + 2), y, each, 3, "#000000");
      rect(b, x + i * (each + 2) + 1, y + 1, (each - 2) * Math.min(1, Math.max(0, global - i)), 1, COLOUR.gold);
    }
  }
  bar(b, x, y + 3, w, 14, state.adrenaline / 100, COLOUR.adrenaline);
  text(b, `${Math.round(state.adrenaline)}%`, x + w / 2, y + 14, 11, "center", state.adrenaline > 52 ? "#111316" : "#ffffff");

  let row = y + 19;
  const blocks = (held: number, most: number, colour: string, gold: number) => {
    const each = (w - 2 * (most - 1)) / most;
    for (let i = 0; i < most; i++) {
      rect(b, x + i * (each + 2), row, each, 6, "#000000");
      rect(b, x + i * (each + 2) + 1, row + 1, each - 2, 4, i < gold ? COLOUR.gold : i < held ? colour : COLOUR.block);
    }
    row += 8;
  };
  if (state.style === "necromancy") {
    blocks(state.souls, MOST.souls, COLOUR.souls, state.souls === MOST.souls ? MOST.souls : 0);
    blocks(state.necrosis, MOST.necrosis, COLOUR.necrosis, Math.floor(state.necrosis / 6) * 6);
  } else if (state.style === "melee") blocks(state.bloodlust, MOST.bloodlust, COLOUR.bloodlust, Math.floor(state.bloodlust / 4) * 4);
  castBar(b, x, row, w);
}

function castBar(b: Brush, x: number, y: number, w: number) {
  const { channel, now, style } = b.fight.state;
  if (channel === null) return;
  const fills = channel.id === "snipe";
  const remaining = fills ? 1 - share(b, channel) : share(b, channel);
  rect(b, x, y, w, 18, "#000000");
  b.icon(b.ctx, channel.id, x + 1, y + 1, 16);
  const [fx, fw] = [x + 18, w - 19];
  bar(b, fx - 1, y, fw + 2, 18, remaining, STYLE_COLOUR[style]);
  const length = channel.until - channel.from;
  for (const hit of channel.hits.slice(0, -1)) rect(b, fx + fw * (fills ? hit / length : 1 - hit / length), y + 1, 1, 16, "#000000");
  rect(b, fx + fw * remaining - 2, y + 1, 2, 16, "#ffffff");
  text(b, ABILITIES[channel.id].name, fx + 5, y + 13.5, 13);
  text(b, `${(Math.ceil((channel.until - now) / 0.6) * 0.6).toFixed(1)}s`, x + w - 6, y + 13.5, 13, "right");
}

/** The damage dealt since the fight began, over the abilities used most. */
export function damageMeter(b: Brush, x: number, y: number, w = 212) {
  const { state } = b.fight;
  const rows = [...state.casts].sort((one, two) => two[1] - one[1]).slice(0, 5);
  const time = Math.max(1, (state.target.down ? state.lastHit : state.now) - state.began);
  rect(b, x, y, w, 171, COLOUR.panelEdge);
  rect(b, x + 1, y + 1, w - 2, 169, COLOUR.panel);
  fitted(b, "Training dummy", x + 8, y + 21, 13, w - 88);
  text(b, `${Math.floor(time / 60)}:${String(Math.floor(time % 60)).padStart(2, "0")}`, x + w - 38, y + 21, 13, "right");
  rect(b, x + w - 32, y + 7, 24, 20, COLOUR.rowEdge);
  rect(b, x + w - 31, y + 8, 22, 18, COLOUR.row);
  for (let i = 0; i < 3; i++) rect(b, x + w - 26, y + 12 + 4 * i, 12, 2, "#ffffff");
  text(b, `${short((state.damage / time) * 60)} dpm`, x + 8, y + 46, 13, "left", COLOUR.rate);
  text(b, `${short(state.damage)} total`, x + w - 8, y + 46, 13, "right");
  rect(b, x + 8, y + 59, w - 16, 1, COLOUR.panelEdge);
  rows.forEach(([id, casts], i) => {
    const ry = y + 64 + i * 20;
    const style = styleOf(id);
    rect(b, x + 8, ry, 18, 18, COLOUR.rowEdge);
    b.icon(b.ctx, id, x + 9, ry + 1, 16);
    rect(b, x + 32, ry, w - 40, 18, COLOUR.row);
    rect(b, x + 32, ry, ((w - 40) * casts) / rows[0]![1], 18, style ? STYLE_COLOUR[style] : COLOUR.anyStyle);
    fitted(b, ABILITIES[id].name.replace("Conjure ", ""), x + 38, ry + 13, 11, w - 80);
    text(b, String(casts), x + w - 14, ry + 13, 11, "right");
  });
}

/** The nameplate over the target, its middle at x: its debuffs, name and health. */
export function nameplate(b: Brush, x: number, y: number) {
  const { health, most, down } = b.fight.state.target;
  if (down) return;
  const w = 190;
  targetDebuffs(b).slice(0, 5).forEach(({ span, icon }, i) => {
    iconTile(b, icon, x - w / 2 + i * 32, y, 29);
    edge(b, x - w / 2 + i * 32, y, 29, "#ff8a1f");
    text(b, seconds(left(b, span)), x - w / 2 + i * 32 + 14.5, y + 19, 13, "center");
  });
  bar(b, x - w / 2, y + 33, w, 20, health / most, COLOUR.target, COLOUR.empty);
  text(b, "Training dummy", x - w / 2 + 5, y + 47.5, 12);
  text(b, percent(health / most), x + w / 2 - 5, y + 47.5, 12, "right");
}

/** The name and cost of a tile's ability, over it. */
export function tooltip(b: Brush, { id, x, y, size }: Tile, width: number) {
  const { name, cooldown } = ABILITIES[id];
  const cost = b.fight.adrenaline(id);
  const facts = [
    cost > 0 ? `Builds ${cost}% adrenaline` : cost < 0 ? `Costs ${-cost}% adrenaline` : null,
    cooldown !== undefined ? `${cooldown}s cooldown` : null,
  ].filter((fact) => fact !== null);
  b.ctx.font = 'bold 11px Verdana, "DejaVu Sans", sans-serif';
  const w = Math.max(...[name, ...facts].map((line) => b.ctx.measureText(line).width)) + 16;
  const h = 10 + 16 * (1 + facts.length);
  const tx = Math.min(width - w - 2, Math.max(2, x + size / 2 - w / 2));
  const ty = y - h - 4;
  rect(b, tx, ty, w, h, "#6b645c");
  rect(b, tx + 1, ty + 1, w - 2, h - 2, "#1a1816");
  text(b, name, tx + 8, ty + 17, 11, "left", COLOUR.gold);
  facts.forEach((fact, i) => text(b, fact, tx + 8, ty + 33 + 16 * i, 11));
}
