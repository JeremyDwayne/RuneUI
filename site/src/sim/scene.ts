/** The fight in front of the HUD: you, two of your party, the training dummy, and what flies between them. */
import type { AbilityId, Style } from "./abilities";
import { TRAVEL, type Fight, type FightEvent } from "./fight";
import { text, type Brush } from "./hud";

type Point = { x: number; y: number };
export type Places = { you: Point; dummy: Point; allies: Point[]; };
type Moving = { born: number; lasts: number; draw: (age: number) => void };

const GLOW: Record<Style, string> = { necromancy: "#b27bff", magic: "#5cc4ff", ranged: "#9be36a", melee: "#ffb04d" };
const BIG = new Set<AbilityId>(["deathSkulls", "omnipower", "sunshine", "tsunami", "weaponSpecial", "essenceOfFinality", "volleyOfSouls", "snipe"]);

export function createScene(reduced: boolean) {
  let moving: Moving[] = [];
  let struck = -Infinity;
  let fell = -Infinity;
  let rose = -Infinity;
  let cast = -Infinity;
  let splats = 0;

  return {
    /** Whether anything is still moving at now. */
    moving: (now: number) => moving.length > 0 || now - struck < 0.5 || now - fell < 0.6 || now - rose < 0.4 || now - cast < 0.35,

    /** Starts what each event shows. */
    show(b: Brush, places: Places, events: FightEvent[]) {
      const { now, style } = b.fight.state;
      const { you, dummy } = places;
      const add = (lasts: number, draw: Moving["draw"], delay = 0) => moving.push({ born: now + delay, lasts, draw });
      for (const event of events) {
        if (event.kind === "down") fell = now;
        else if (event.kind === "up") rose = now;
        else if (event.kind === "cast") {
          cast = now;
          if (event.id === "surge" || event.id === "dive" || event.id === "escape") add(0.35, (age) => streak(b, you, age, event.id === "escape" ? -1 : 1));
        } else {
          struck = now;
          const big = BIG.has(event.id);
          const spot = { x: dummy.x + ((splats * 37) % 70) - 35, y: dummy.y - 70 - ((splats++ * 23) % 40) };
          const words = event.amount.toLocaleString("en-US");
          add(1, (age) => {
            b.ctx.globalAlpha = Math.min(1, (1 - age) * 3);
            text(b, words, spot.x, spot.y - (reduced ? 0 : age * 34), event.critical ? 19 : 14, "center", event.critical ? "#ffd24a" : "#ffffff");
            b.ctx.globalAlpha = 1;
          });
          if (!reduced) add(big ? 0.45 : 0.25, (age) => burst(b, { x: dummy.x, y: dummy.y - 62 }, age, big ? 52 : 24, GLOW[style]));
        }
      }
    },

    /** Sends a cast at the dummy, one missile for each of its hits that lands within a second. */
    launch(b: Brush, places: Places, times: number[]) {
      if (reduced) return;
      const { now, style } = b.fight.state;
      times.forEach((time, i) => moving.push({ born: now + time, lasts: TRAVEL, draw: (age) => missile(b, style, places, age, i) }));
    },

    draw(b: Brush, places: Places) {
      const { now, style, target, effects } = b.fight.state;
      moving = moving.filter(({ born, lasts }) => now < born + lasts);
      const { you, dummy, allies } = places;
      allies.forEach((ally) => ellipse(b, ally, 22, "#16130f"));
      ellipse(b, you, 46, "#1c1813");
      ellipse(b, dummy, 58, "#1c1813");
      const zone = (["sunshine", "livingDeath", "weaponSpecial"] as const).some((id) => (effects.get(id)?.until ?? 0) > now);
      if (zone) ring(b, you, 58, GLOW[style]);
      allies.forEach((ally, i) => {
        person(b, ally, 0.78, "#39332b", null, 0);
        text(b, ["Tamsin", "Brunt"][i] ?? "", ally.x, ally.y - 74, 11, "center");
      });
      if ((effects.get("undeadArmy")?.until ?? 0) > now) [-46, 44].forEach((dx, i) => ghost(b, { x: you.x + dx, y: you.y + 6 + i * 4 }));
      const reach = reduced ? 0 : Math.max(0, 1 - (now - cast) / 0.35);
      person(b, { x: you.x + reach * 6, y: you.y }, 1, "#4a4137", style, reach);
      const tilt = target.down ? Math.min(1, (now - fell) / 0.4) ** 2 * 1.45 : reduced ? 0 : wobble(now - struck);
      const rise = now - rose < 0.35 ? (now - rose) / 0.35 : 1;
      trainingDummy(b, dummy, tilt, rise);
      for (const { born, lasts, draw } of moving) if (now >= born) draw((now - born) / lasts);
    },
  };
}

/** The times of a cast's hits a missile is sent for. */
export function missiles(fight: Fight, id: AbilityId, hits: number, channel?: number) {
  const { channel: now } = fight.state;
  return channel !== undefined && now?.id === id ? now.hits : Array.from({ length: Math.min(hits, 5) }, (_, i) => i * 0.15);
}

const wobble = (age: number) => (age < 0.5 ? Math.sin(age * 26) * 0.14 * (1 - age / 0.5) : 0);

function ellipse({ ctx }: Brush, { x, y }: Point, r: number, colour: string) {
  ctx.fillStyle = colour;
  ctx.beginPath();
  ctx.ellipse(x, y, r, r * 0.24, 0, 0, Math.PI * 2);
  ctx.fill();
}

function ring({ ctx }: Brush, { x, y }: Point, r: number, colour: string) {
  ctx.strokeStyle = colour;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.ellipse(x, y, r, r * 0.26, 0, 0, Math.PI * 2);
  ctx.stroke();
}

function shape({ ctx }: Brush, path: string, colour: string) {
  ctx.fillStyle = colour;
  ctx.fill(new Path2D(path));
}

function line({ ctx }: Brush, path: string, colour: string, width: number) {
  ctx.strokeStyle = colour;
  ctx.lineWidth = width;
  ctx.lineCap = "round";
  ctx.lineJoin = "round";
  ctx.stroke(new Path2D(path));
}

/** A robed figure 92 tall with its feet at the point, facing right, holding a weapon of style. */
function person(b: Brush, { x, y }: Point, scale: number, colour: string, style: Style | null, reach: number) {
  const { ctx } = b;
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(scale, scale);
  shape(b, "M-20 0C-18-26-15-44-12-58Q0-68 12-58C15-44 19-24 22 0Q0 6-20 0z", colour);
  shape(b, "M-12-58Q-15-80 0-88Q14-82 13-62Q2-54-12-58z", colour);
  shape(b, "M2-63Q3-76 11-76Q14-68 11-60Q5-58 2-63z", "#0e0c09");
  if (style !== null) {
    line(b, "M-12-58Q0-50 12-58M-13-32Q2-27 17-32", GLOW[style], 2);
    ctx.save();
    ctx.translate(10, -48);
    ctx.rotate(-0.5 * reach);
    line(b, "M-4 0L16 4", colour, 9);
    weapon(b, style);
    ctx.restore();
  }
  ctx.restore();
}

function weapon(b: Brush, style: Style) {
  const glow = GLOW[style];
  if (style === "magic") {
    line(b, "M17 40L17-34", "#6f5a3c", 4);
    shape(b, "M17-56L25-44L17-32L9-44z", glow);
  } else if (style === "necromancy") {
    line(b, "M17 6L17-8", "#8f8674", 3);
    line(b, "M8 8H26L23 26H11z", "#8f8674", 3);
    shape(b, "M17 9Q25 18 17 25Q9 18 17 9z", glow);
  } else if (style === "ranged") {
    line(b, "M12-30Q38 4 12 38", "#a87b45", 4);
    line(b, "M12-30L12 38M4 4L36 4", glow, 1.5);
  } else {
    line(b, "M12 8L20 0", "#6f5a3c", 5);
    line(b, "M10-2L24 10", "#c9a35a", 4);
    line(b, "M20 0L48-34", glow, 6);
  }
}

function ghost(b: Brush, { x, y }: Point) {
  const { ctx } = b;
  ctx.save();
  ctx.translate(x, y);
  ctx.globalAlpha = 0.85;
  shape(b, "M-11 0V-24Q-11-40 0-40Q11-40 11-24V0L6-5L0 0L-6-5z", "#4b3a69");
  shape(b, "M-6-27h4v5h-4zM2-27h4v5h-4z", "#d9c2ff");
  ctx.restore();
}

/** A sack of straw on a post, 116 tall, leaning by tilt and as tall as rise. */
function trainingDummy(b: Brush, { x, y }: Point, tilt: number, rise: number) {
  const { ctx } = b;
  ctx.save();
  ctx.translate(x, y);
  shape(b, "M-24 3L-5-6H5L24 3z", "#4a3a26");
  ctx.rotate(tilt);
  ctx.scale(1, rise);
  shape(b, "M-5 0V-40H5V0z", "#5f4a30");
  line(b, "M-46-74L46-74", "#5f4a30", 8);
  line(b, "M-46-74l-9-6m9 6l-11 0m11 0l-9 6M46-74l9-6m-9 6l11 0m-11 0l9 6", "#d9b768", 2.5);
  shape(b, "M-22-84Q0-92 22-84Q30-56 21-32Q0-24-21-32Q-30-56-22-84z", "#a98753");
  shape(b, "M8-88Q18-88 22-84Q30-56 21-32Q14-29 6-28Q20-56 8-88z", "#8d6e41");
  line(b, "M-20-31l-3 8m9-6l-1 9m8-8v9m8-9l1 9m7-11l4 8", "#d9b768", 2.5);
  for (const [r, colour] of [[15, "#efe3c8"], [10, "#a3241b"], [5, "#efe3c8"]] as const) {
    ctx.fillStyle = colour;
    ctx.beginPath();
    ctx.arc(-1, -58, r, 0, Math.PI * 2);
    ctx.fill();
  }
  shape(b, "M-15-90Q-18-116 0-117Q18-116 15-90Q0-82-15-90z", "#c09c63");
  line(b, "M-13-90Q0-84 13-90", "#5f4a30", 3);
  line(b, "M-9-107l6 6m0-6l-6 6M3-107l6 6m0-6l-6 6M-6-95h12", "#2a2018", 2);
  ctx.restore();
}

function burst({ ctx }: Brush, { x, y }: Point, age: number, size: number, colour: string) {
  ctx.save();
  ctx.globalAlpha = 1 - age;
  ctx.strokeStyle = colour;
  ctx.lineWidth = 3 * (1 - age) + 1;
  ctx.beginPath();
  for (let i = 0; i < 9; i++) {
    const angle = (i / 9) * Math.PI * 2 + size;
    const [from, to] = [size * age * 0.7, size * (0.35 + age * 0.75)];
    ctx.moveTo(x + Math.cos(angle) * from, y + Math.sin(angle) * from);
    ctx.lineTo(x + Math.cos(angle) * to, y + Math.sin(angle) * to);
  }
  ctx.stroke();
  ctx.restore();
}

function streak({ ctx }: Brush, { x, y }: Point, age: number, way: number) {
  ctx.save();
  ctx.globalAlpha = 1 - age;
  ctx.strokeStyle = "#dfe4ea";
  ctx.lineWidth = 2;
  ctx.beginPath();
  [-70, -48, -26].forEach((dy, i) => {
    const from = x - way * (28 + i * 6 + age * 30);
    ctx.moveTo(from, y + dy);
    ctx.lineTo(from - way * (46 - i * 8), y + dy);
  });
  ctx.stroke();
  ctx.restore();
}

function missile(b: Brush, style: Style, { you, dummy }: Places, age: number, i: number) {
  const { ctx } = b;
  const from = { x: you.x + 34, y: you.y - 56 };
  const to = { x: dummy.x - 12, y: dummy.y - 62 };
  const lift = style === "ranged" ? 12 : 26 + (i % 3) * 14;
  const at = (t: number) => ({ x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t - Math.sin(t * Math.PI) * lift * (i % 2 ? -0.6 : 1) });
  const head = at(age);
  if (style === "melee") {
    ctx.save();
    ctx.globalAlpha = Math.sin(age * Math.PI);
    ctx.strokeStyle = GLOW.melee;
    ctx.lineWidth = 7;
    ctx.lineCap = "round";
    ctx.beginPath();
    const way = i % 2 ? -1 : 1;
    ctx.arc(to.x, to.y, 46, way * (-2.2 + age * 2.4), way * (-1.3 + age * 2.8), way < 0);
    ctx.stroke();
    ctx.restore();
    return;
  }
  if (style === "ranged") {
    const back = at(age - 0.09);
    ctx.save();
    ctx.translate(head.x, head.y);
    ctx.rotate(Math.atan2(head.y - back.y, head.x - back.x));
    line(b, "M-34 0H0", "#a87b45", 3);
    shape(b, "M12 0L-2-6V6z", GLOW.ranged);
    line(b, "M-34 0l-7-5m7 5l-7 5", "#efe3c8", 2);
    ctx.restore();
    return;
  }
  for (let n = 9; n >= 0; n--) {
    const { x, y } = at(Math.max(0, age - n * 0.028));
    ctx.globalAlpha = n === 0 ? 1 : 0.5 * (1 - n / 10);
    ctx.fillStyle = n === 0 ? "#ffffff" : GLOW[style];
    ctx.beginPath();
    ctx.arc(x, y, n === 0 ? 5 : 11 - n, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.globalAlpha = 1;
}
