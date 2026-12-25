/** Puts the playable HUD on a canvas: its layout, the keys and clicks that cast, and the loop that redraws it. */
import { ABILITIES, bars, type AbilityId, type Style } from "./abilities";
import { openingFight } from "./fight";
import {
  abilityTile, damageMeter, debuffBars, defensiveBuffs, nameplate, partyFrames, playerFrame, resourceBars, targetFrame, tooltip, upkeepRow,
  type Brush, type Tile,
} from "./hud";
import { loadIcons } from "./icons";
import { createScene, missiles, type Places } from "./scene";

type Layout = { w: number; h: number; places: Places; hud: (b: Brush) => Tile[] };

/** Draws tiles in a row from x, or centred on it, and gives where each is. */
function row(b: Brush, tiles: { id: AbilityId; key: string }[], x: number, y: number, size: number, centred = true): Tile[] {
  const from = centred ? x - (tiles.length * (size + 2) - 2) / 2 : x;
  const placed = tiles.map((tile, i) => ({ ...tile, x: from + i * (size + 2), y, size }));
  for (const tile of placed) abilityTile(b, tile);
  return placed;
}

/** The plugin's default places around the middle of a wide screen, with the party and the meter at the sides. */
const WIDE: Layout = {
  w: 1120,
  h: 516,
  places: { you: { x: 440, y: 226 }, dummy: { x: 700, y: 226 }, allies: [{ x: 262, y: 206 }, { x: 338, y: 190 }] },
  hud(b) {
    const middle = 560;
    const y = 330;
    const on = bars(b.fight.state.style);
    partyFrames(b, 44, 14);
    damageMeter(b, 898, 14);
    nameplate(b, 700, 40);
    defensiveBuffs(b, middle, y - 81);
    playerFrame(b, middle - 410, y, 220, 40);
    targetFrame(b, middle + 190, y, 220, 40);
    debuffBars(b, middle + 190, y + 42, 220);
    resourceBars(b, middle - 188, y + 42, 376);
    return [
      ...row(b, on.conjures, middle - 410, y - 76, 40, false),
      upkeepRow(b, on.upkeep[0]!.key, middle - 410, y - 34),
      ...row(b, on.major, middle, y - 39, 35),
      ...row(b, on.rotation, middle, y, 40),
      ...row(b, on.utility, middle, y + 111, 30),
      ...row(b, on.defensives, middle, y + 143, 30),
    ];
  },
};

/** The same parts stacked for a phone. */
const NARROW: Layout = {
  w: 400,
  h: 602,
  places: { you: { x: 90, y: 196 }, dummy: { x: 292, y: 196 }, allies: [] },
  hud(b) {
    const y = 356;
    const on = bars(b.fight.state.style);
    nameplate(b, 292, 14);
    playerFrame(b, 12, 212, 186, 40);
    targetFrame(b, 202, 212, 186, 40);
    debuffBars(b, 202, 254, 186);
    resourceBars(b, 12, y + 42, 376);
    partyFrames(b, 12, 556, 376);
    return [
      upkeepRow(b, on.upkeep[0]!.key, 12, 256),
      ...row(b, on.conjures, 12, 288, 30, false),
      ...row(b, on.major, 200, y - 37, 35),
      ...row(b, on.rotation, 200, y, 40),
      ...row(b, on.utility, 200, y + 105, 34),
      ...row(b, on.defensives, 200, y + 141, 35),
    ];
  },
};

export async function play(canvas: HTMLCanvasElement, weapons: HTMLElement) {
  const ctx = canvas.getContext("2d");
  if (ctx === null) return;
  const icon = await loadIcons();
  const fight = openingFight();
  const scene = createScene(matchMedia("(prefers-reduced-motion: reduce)").matches);
  const b: Brush = { ctx, icon, fight, pressed: null };
  let layout = WIDE;
  let tiles: Tile[] = [];
  let hovered: string | null = null;
  let seen = false;
  let started = false;
  let last: number | null = null;
  let frame = 0;

  function draw() {
    const { width } = canvas.getBoundingClientRect();
    layout = width < 760 ? NARROW : WIDE;
    canvas.style.aspectRatio = `${layout.w} / ${layout.h}`;
    const scale = (width / layout.w) * Math.min(2, devicePixelRatio);
    const [w, h] = [Math.round(layout.w * scale), Math.round(layout.h * scale)];
    if (canvas.width !== w || canvas.height !== h) Object.assign(canvas, { width: w, height: h });
    ctx!.setTransform(scale, 0, 0, scale, 0, 0);
    ctx!.clearRect(0, 0, layout.w, layout.h);
    scene.draw(b, layout.places);
    tiles = layout.hud(b);
    const tile = tiles.find(({ key }) => key === hovered);
    if (tile) tooltip(b, tile, layout.w);
  }

  function show() {
    const events = fight.drain();
    scene.show(b, layout.places, events);
    for (const event of events) {
      if (event.kind !== "cast") continue;
      const { damage, hits = 1, channel, over } = ABILITIES[event.id];
      if (damage !== undefined && !(over !== undefined && ABILITIES[event.id].effect !== undefined)) {
        scene.launch(b, layout.places, missiles(fight, event.id, over !== undefined ? 1 : hits, channel));
      }
    }
  }

  /** Redraws every frame while the fight runs, and stops once nothing is left to count down. */
  function step(time: number) {
    frame = 0;
    fight.advance(last === null ? 0 : Math.min(0.1, (time - last) / 1000));
    show();
    draw();
    const running = seen && (fight.busy() || scene.moving(fight.state.now));
    last = running ? time : null;
    if (running) frame = requestAnimationFrame(step);
  }
  const wake = () => {
    if (frame === 0) frame = requestAnimationFrame(step);
  };

  function press(key: string) {
    const tile = tiles.find((each) => each.key === key);
    if (!tile) return false;
    b.pressed = key;
    fight.press(tile.id);
    started = true;
    wake();
    return true;
  }
  function release() {
    b.pressed = null;
    draw();
  }

  addEventListener("keydown", (event) => {
    if (!seen || event.ctrlKey || event.metaKey || event.altKey) return;
    if (press(event.key.toUpperCase())) event.preventDefault();
  });
  addEventListener("keyup", release);
  addEventListener("blur", release);

  const tileAt = (event: PointerEvent) => {
    const box = canvas.getBoundingClientRect();
    const x = ((event.clientX - box.left) / box.width) * layout.w;
    const y = ((event.clientY - box.top) / box.height) * layout.h;
    return tiles.find((tile) => x >= tile.x && x < tile.x + tile.size && y >= tile.y && y < tile.y + tile.size)?.key ?? null;
  };
  canvas.addEventListener("pointerdown", (event) => {
    const key = tileAt(event);
    if (key !== null) press(key);
  });
  canvas.addEventListener("pointerup", release);
  canvas.addEventListener("pointermove", (event) => {
    const key = event.pointerType === "mouse" ? tileAt(event) : null;
    if (key === hovered) return;
    hovered = key;
    canvas.style.cursor = key === null ? "" : "pointer";
    draw();
  });
  canvas.addEventListener("pointerleave", () => {
    hovered = null;
    release();
  });

  weapons.addEventListener("change", (event) => {
    fight.wield((event.target as HTMLInputElement).value as Style);
    if (started) wake();
    else draw();
  });

  new ResizeObserver(draw).observe(canvas);
  // The fight waits for the first key, and stops while the canvas is off the screen.
  new IntersectionObserver(([entry]) => {
    seen = entry!.isIntersecting;
    if (seen && started) wake();
  }, { threshold: 0.4 }).observe(canvas);
}
