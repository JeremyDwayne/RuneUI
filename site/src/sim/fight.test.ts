import { expect, test } from "vitest";
import { createFight, GLOBAL_COOLDOWN, openingFight, type Fight } from "./fight";

/** A fight whose hits never vary: no criticals, and always the average damage. */
const steady = () => createFight(() => 0.5);
const casts = (fight: Fight) => fight.drain().flatMap((event) => (event.kind === "cast" ? [event.id] : []));

test("a press during the global cooldown is cast when it ends, and only the last one is kept", () => {
  const fight = steady();
  fight.press("touchOfDeath");
  fight.press("soulSap");
  fight.press("necromancyBasic");
  expect(casts(fight)).toEqual(["touchOfDeath"]);
  fight.advance(GLOBAL_COOLDOWN);
  expect(casts(fight)).toEqual(["necromancyBasic"]);
});

test("movement does not wait for the global cooldown, and each use takes a charge", () => {
  const fight = steady();
  fight.press("touchOfDeath");
  fight.press("surge");
  fight.press("surge");
  fight.press("surge");
  expect(casts(fight)).toEqual(["touchOfDeath", "surge", "surge"]);
  fight.advance(20.4);
  expect(fight.cooldown("surge").left).toBe(1);
});

test("an ability needs its adrenaline, and necrosis pays for Finger of Death", () => {
  const fight = steady();
  fight.press("livingDeath");
  expect(casts(fight)).toEqual([]);
  fight.press("touchOfDeath");
  expect(fight.state.adrenaline).toBe(69);
  expect(fight.adrenaline("fingerOfDeath")).toBe(-20);
  fight.advance(GLOBAL_COOLDOWN);
  fight.press("fingerOfDeath");
  expect(fight.state.adrenaline).toBe(49);
  expect(fight.state.necrosis).toBe(0);
});

test("a channel lands its hits over its length and holds the next cast until it ends", () => {
  const fight = steady();
  fight.wield("magic");
  fight.press("asphyxiate");
  fight.press("magicBasic");
  fight.advance(4.1);
  expect(fight.drain().filter(({ kind }) => kind === "hit")).toHaveLength(3);
  fight.advance(0.2);
  expect(casts(fight)).toEqual(["magicBasic"]);
});

test("changing weapon stops a channel and the hits it had left", () => {
  const fight = steady();
  fight.wield("magic");
  fight.press("asphyxiate");
  fight.advance(2);
  fight.drain();
  fight.wield("ranged");
  fight.advance(5);
  expect(fight.drain()).toEqual([]);
});

test("Meteor Strike gives adrenaline each tick, and Chaos Roar empowers only the next hit", () => {
  const fight = steady();
  fight.wield("melee");
  fight.press("meteorStrike");
  fight.advance(6);
  expect(fight.state.adrenaline).toBeCloseTo(45);
  fight.drain();
  for (const id of ["chaosRoar", "meleeBasic", "meleeBasic"] as const) {
    fight.press(id);
    fight.advance(GLOBAL_COOLDOWN);
  }
  const [roar, empowered, plain] = fight.drain().flatMap((event) => (event.kind === "hit" ? [event.amount] : []));
  expect(empowered! / plain!).toBeCloseTo(1.75, 2);
  expect(roar).toBeLessThan(plain!);
});

test("a dummy with no health left falls, drops its debuffs, and gets up at full", () => {
  const fight = steady();
  fight.press("vulnerabilityBomb");
  while (!fight.state.target.down) {
    fight.press("necromancyBasic");
    fight.advance(0.6);
  }
  expect(fight.state.debuffs.size).toBe(0);
  expect(fight.usable("necromancyBasic")).toBe(false);
  fight.advance(3);
  expect(fight.state.target).toMatchObject({ down: false, health: fight.state.target.most });
});

test("the meter counts each use since the fight's first attack", () => {
  const fight = steady();
  fight.press("surge");
  fight.press("touchOfDeath");
  fight.advance(GLOBAL_COOLDOWN);
  fight.press("necromancyBasic");
  fight.advance(GLOBAL_COOLDOWN);
  fight.press("necromancyBasic");
  expect([...fight.state.casts]).toEqual([["touchOfDeath", 1], ["necromancyBasic", 2]]);
});

test("the fight comes to rest once the last cooldown ends", () => {
  const fight = openingFight();
  expect(fight.busy()).toBe(true);
  fight.advance(200);
  expect(fight.busy()).toBe(false);
});
