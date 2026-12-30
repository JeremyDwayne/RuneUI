local targeteffects = require("src/track/targeteffects")
local varbit = require("src/game/adapter").varbit

local VULNERABILITY, ENFEEBLE, BLOATED, DEATH_MARK, SMOKE_CLOUD = 14395, 14371, 30098, 30100, 14771

-- Struct ids the specs use for abilities, and the names their structs read.
local BIND, SNARE, CAST_ENFEEBLE = 1, 2, 3
local NAMES = { [BIND] = "Bind", [SNARE] = "Snare", [CAST_ENFEEBLE] = "Enfeeble" }
local BOUND = 14392
local PUNCTURED, BLACK_STONE = id.Sprite.COMBAT_ICON_BUFF_26, id.Sprite.COMBAT_ICON_BUFF_21
local STORM_SHARDS = id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_STORM_SHARDS
local TOXIN = id.Sprite.DEBUFF_ICON_BIK_EVOLVING_TOXIN
local SHATTERING_BONES = id.Sprite.DEBUFF_ICON_NECROMANCY_SHATTERING_BONES
local PARASITE = -52931
local DISMEMBER = id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER
local BOMB = id.Obj.HERB_VULNERABILITY_BOMB

local function nameOf(struct)
  return NAMES[struct] and { name = NAMES[struct] }
end

-- NPCTARGET values the specs target.
local TARGET, OTHER = 25128, 25127

-- One server tick: the tracker ticks, then sees the target, TARGET unless given, and the sprites its frame shows.
local function step(tracker, sprites, target)
  tracker.onTick(nameOf)
  tracker.observe(target or TARGET, sprites)
end

-- Steps the tracker n times with the same sprites and target.
local function steps(tracker, n, sprites, target)
  for _ = 1, n do
    step(tracker, sprites, target)
  end
end

-- A step with the given count of vulnerability bombs in the backpack, nil while it does not read.
local function packStep(tracker, bombs, sprites, target)
  tracker.onTick(nameOf)
  tracker.onPack(function(item)
    return item == BOMB and bombs or nil
  end)
  tracker.observe(target or TARGET, sprites)
end

-- A tracker past its first tick, so the debuffs it sees next are newly applied.
local function timed()
  local tracker = targeteffects.tracker(varbit)
  step(tracker, {})
  return tracker
end

describe("targeteffects.tracker", function()
  it("shows no debuffs before any var arrives", function()
    local debuffs = targeteffects.tracker(varbit).debuffs()
    assert.are.same({ {}, {}, true }, { debuffs.sprites, debuffs.stacks, debuffs.complete })
  end)

  it("lists known bits from several vars in the order the game's target panel shows them", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20 | 0x80)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_8", 0, 0x80)
    tracker.onVar("COMBATV2_TARGET_EFFECTS", 0, 0x20000000)
    local debuffs = tracker.debuffs()
    assert.are.same({ VULNERABILITY, SMOKE_CLOUD, BLOATED, DEATH_MARK }, debuffs.sprites)
    assert.is_true(debuffs.complete)
  end)

  it("drops a debuff once its bit clears", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20 | 0x80)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0x20 | 0x80, 0x80)
    assert.are.same({ DEATH_MARK }, tracker.debuffs().sprites)
  end)

  it("reports an unknown set bit as incomplete and keeps the known debuffs", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20 | 0x2000)
    local debuffs = tracker.debuffs()
    assert.are.same({ BLOATED }, debuffs.sprites)
    assert.is_false(debuffs.complete)
  end)

  it("reads the top bit when the game sends it as a negative number", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_5", 0, -2146959360)
    local debuffs = tracker.debuffs()
    assert.are.same({ 26104, 17255 }, debuffs.sprites)
    assert.is_true(debuffs.complete)
  end)

  it("counts the stacks of Punctured and black stone arrows from their varbits", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_12", 0, 212 << 13)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_7", 0, 20 << 23)
    assert.are.same({ [PUNCTURED] = 212, [BLACK_STONE] = 20 }, tracker.debuffs().stacks)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_12", 212 << 13, 0)
    assert.are.same({ [BLACK_STONE] = 20 }, tracker.debuffs().stacks)
  end)

  it("counts Storm Shards, Evolving Toxin and Shattering bones, the last from a var of its own", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_6", 0, 0x2 | 7 << 2)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_9", 0, 150 << 20)
    tracker.onVar("COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES_ARMOUR_REDUCTION", 0, 12)
    assert.are.same({ [STORM_SHARDS] = 7, [TOXIN] = 150, [SHATTERING_BONES] = 12 }, tracker.debuffs().stacks)
  end)

  it("shows Storm Shards and Shattering bones for as long as the game's own bits are set", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_6", 0, 0x2 | 7 << 2)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x1000)
    tracker.onVar("COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES_ARMOUR_REDUCTION", 0, 15)
    assert.are.same({ STORM_SHARDS, SHATTERING_BONES }, tracker.debuffs().sprites)
    assert.is_true(tracker.debuffs().complete)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0x1000, 0)
    assert.are.same({ STORM_SHARDS }, tracker.debuffs().sprites)
  end)

  it("shows Abyssal Parasite under the scourge's icon, counted, and restarted by each stack", function()
    local tracker = timed()
    for count = 1, 3 do
      tracker.onVar("COMBATV2_TARGET_EFFECTS_9", 0, 0x800 | count << 12)
      steps(tracker, 2, tracker.debuffs().sprites)
    end
    local debuffs = tracker.debuffs()
    assert.are.same({ { PARASITE }, { [PARASITE] = 3 }, true }, { debuffs.sprites, debuffs.stacks, debuffs.complete })
    assert.are.same({ [PARASITE] = { left = 14, full = 15 } }, tracker.timers())
  end)

  it("counts neither of two debuffs that share an icon while both are on", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_6", 0, 5 << 23)
    assert.are.same({ [BLACK_STONE] = 5 }, tracker.debuffs().stacks)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_7", 0, 20 << 23)
    assert.are.same({}, tracker.debuffs().stacks)
  end)

  it("hides the old target's counts on the tick its target changes", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES_ARMOUR_REDUCTION", 0, 12)
    tracker.onTick(nameOf)
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    tracker.onTick(nameOf)
    assert.are.same({}, tracker.debuffs().stacks)
  end)

  it("restarts Evolving Toxin's 30 seconds with each new stack", function()
    local tracker = timed()
    for count = 1, 2 do
      tracker.onVar("COMBATV2_TARGET_EFFECTS_9", 0, count << 20)
      steps(tracker, 5, { TOXIN })
    end
    assert.are.same({ [TOXIN] = { left = 46, full = 50 } }, tracker.timers())
  end)

  it("restarts Punctured as its count rises, until a full count hides any renewal", function()
    local tracker = timed()
    local function hit(count)
      tracker.onVar("COMBATV2_TARGET_EFFECTS_12", 0, count << 13)
      step(tracker, { PUNCTURED })
    end
    hit(1)
    steps(tracker, 10, { PUNCTURED })
    assert.are.same({ [PUNCTURED] = { left = 40, full = 50 } }, tracker.timers())
    hit(2)
    assert.are.same({ [PUNCTURED] = { left = 50, full = 50 } }, tracker.timers())
    hit(250)
    assert.are.same({}, tracker.timers())
  end)

  it("times no Punctured already on a new target from its count", function()
    local tracker = timed()
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    step(tracker, {}, OTHER)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_12", 0, 30 << 13)
    step(tracker, { PUNCTURED }, OTHER)
    assert.are.same({}, tracker.timers())
  end)

  it("learns a longer Dismember from gear once it has run its course, and a shorter one run twice", function()
    local tracker = timed()
    -- The length a Dismember shows, which then runs for ticks.
    local function run(ticks)
      step(tracker, { DISMEMBER })
      local full = tracker.timers()[DISMEMBER].full
      steps(tracker, ticks - 1, { DISMEMBER })
      step(tracker, {})
      return full
    end
    assert.are.equal(16, run(22))
    -- The target died partway through the first of these.
    assert.are.equal(22, run(18))
    assert.are.equal(22, run(16))
    assert.are.equal(22, run(16))
    assert.are.equal(16, run(16))
  end)

  it("learns no length from a debuff cut short or on for longer than gear allows", function()
    local tracker = timed()
    for _, ticks in ipairs({ 5, 60 }) do
      steps(tracker, ticks, { DISMEMBER })
      step(tracker, {})
    end
    step(tracker, { DISMEMBER })
    assert.are.equal(16, tracker.timers()[DISMEMBER].full)
  end)

  it("ignores other vars and returns the same result until a target effect var changes", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20)
    local first = tracker.debuffs()
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0x20, 0x20)
    tracker.onVar("LIFEPOINTS", 9900, 9800)
    assert.are.equal(first, tracker.debuffs())
  end)

  it("counts a debuff's length down from the tick it shows on the target", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 35, full = 35 } }, tracker.timers())
    step(tracker, { BLOATED })
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 33, full = 35 } }, tracker.timers())
  end)

  it("holds a timer at its last tick for a debuff that outlasts it by a few, then drops it", function()
    local tracker = timed()
    steps(tracker, 39, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 1, full = 35 } }, tracker.timers())
    step(tracker, { BLOATED })
    assert.are.same({}, tracker.timers())
  end)

  it("drops the time of a debuff that only a renewal keeps on past its length", function()
    local tracker = timed()
    steps(tracker, 106, { VULNERABILITY })
    assert.are.same({ [VULNERABILITY] = { left = 1, full = 102 } }, tracker.timers())
    step(tracker, { VULNERABILITY })
    assert.are.same({}, tracker.timers())
  end)

  it("is settled two ticks after the target changes, once no var can still be the old target's", function()
    local tracker = timed()
    steps(tracker, 2, { BLOATED })
    local settled = { tracker.settled() }
    for i = 2, 4 do
      step(tracker, { BLOATED }, OTHER)
      settled[i] = tracker.settled()
    end
    assert.are.same({ true, false, false, true }, settled)
  end)

  it("times no debuff shown at load or on a new target", function()
    local tracker = targeteffects.tracker(varbit)
    step(tracker, { VULNERABILITY })
    assert.are.same({}, tracker.timers())
    step(tracker, { VULNERABILITY, BLOATED }, OTHER)
    assert.are.same({}, tracker.timers())
    step(tracker, { VULNERABILITY, BLOATED, SMOKE_CLOUD }, OTHER)
    assert.are.same({ [SMOKE_CLOUD] = { left = 201, full = 201 } }, tracker.timers())
  end)

  it("times the debuff that opens a fight on a new target", function()
    local tracker = timed()
    step(tracker, {}, -1)
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, CAST_ENFEEBLE)
    step(tracker, { ENFEEBLE })
    assert.are.same({ [ENFEEBLE] = { left = 102, full = 102 } }, tracker.timers())
  end)

  it("gives a debuff the length of the ability that applied it, named up to 2 ticks late", function()
    local tracker = timed()
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, SNARE)
    step(tracker, { BOUND })
    assert.are.same({ [BOUND] = { left = 30, full = 30 } }, tracker.timers())
    tracker = timed()
    step(tracker, { BOUND })
    assert.are.same({}, tracker.timers())
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, BIND)
    step(tracker, { BOUND })
    assert.are.same({ [BOUND] = { left = 19, full = 20 } }, tracker.timers())
  end)

  it("restarts a debuff when its ability is used again, unless that ability keeps it", function()
    local tracker = timed()
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, SNARE)
    step(tracker, { ENFEEBLE, BOUND })
    steps(tracker, 10, { ENFEEBLE, BOUND })
    -- Each use arrives after its server tick, as a debuff's own bit does, and is named on the next.
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", SNARE, CAST_ENFEEBLE)
    step(tracker, { ENFEEBLE, BOUND })
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", CAST_ENFEEBLE, SNARE)
    step(tracker, { ENFEEBLE, BOUND })
    assert.are.same({
      [ENFEEBLE] = { left = 100, full = 102 },
      [BOUND] = { left = 18, full = 30 },
    }, tracker.timers())
  end)

  it("restarts Vulnerability with each bomb, full until its cloud clears, also once its time has run out", function()
    local tracker = timed()
    -- The time left n ticks on, or nil with none.
    local function leftAfter(n)
      steps(tracker, n, { VULNERABILITY })
      local timer = tracker.timers()[VULNERABILITY]
      return timer and timer.left
    end
    packStep(tracker, 9, { VULNERABILITY })
    assert.are.equal(62, leftAfter(40))
    packStep(tracker, 8, { VULNERABILITY })
    assert.are.same({ 102, 101, 1 }, { leftAfter(3), leftAfter(1), leftAfter(100) })
    assert.is_nil(leftAfter(20))
    packStep(tracker, 7, { VULNERABILITY })
    assert.are.equal(102, leftAfter(0))
  end)

  it("restarts nothing as bombs are picked up, put away together or do not read", function()
    local tracker = timed()
    packStep(tracker, 1, { VULNERABILITY })
    for _, bombs in ipairs({ 9, 9, 2, false, 2 }) do
      packStep(tracker, bombs, { VULNERABILITY })
    end
    assert.are.same({ [VULNERABILITY] = { left = 97, full = 102 } }, tracker.timers())
  end)

  it("times a bomb that opens a fight on a new target from its cloud, and an ability used with it", function()
    local tracker = timed()
    packStep(tracker, 9, {}, -1)
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, SNARE)
    packStep(tracker, 8, { VULNERABILITY, BOUND })
    steps(tracker, 4, { VULNERABILITY, BOUND })
    assert.are.same({
      [VULNERABILITY] = { left = 101, full = 102 },
      [BOUND] = { left = 26, full = 30 },
    }, tracker.timers())
  end)

  it("times Vulnerability on a target picked up to 5 ticks after the throw, from when its cloud clears", function()
    -- The time left on a target picked n ticks after the throw, with none targeted until then.
    local function leftAfter(n)
      local tracker = timed()
      packStep(tracker, 9, {}, -1)
      packStep(tracker, 8, {}, -1)
      steps(tracker, n - 1, {}, -1)
      step(tracker, { VULNERABILITY })
      local timer = tracker.timers()[VULNERABILITY]
      return timer and timer.left
    end
    assert.are.same({ 102, 102, 100 }, { leftAfter(2), leftAfter(3), leftAfter(5) })
    assert.is_nil(leftAfter(6))
  end)

  it("keeps the time of a bomb through the tick a debuff both targets have is hidden after a swap", function()
    local tracker = targeteffects.tracker(varbit)
    local bit = varbit("COMBATV2_TARGET_SIDE_PANEL_TARGET_VULNERABILITY")
    tracker.onVar(bit.base, 0, bit.mask)
    packStep(tracker, 9, tracker.debuffs().sprites)
    packStep(tracker, 8, tracker.debuffs().sprites)
    steps(tracker, 4, tracker.debuffs().sprites)
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    tracker.observe(OTHER, tracker.debuffs().sprites)
    for _ = 1, 2 do
      tracker.onTick(nameOf)
      tracker.observe(OTHER, tracker.debuffs().sprites)
    end
    assert.are.same({ [VULNERABILITY] = { left = 99, full = 102 } }, tracker.timers())
  end)

  it("keeps a target's timers while the player targets another and comes back", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    steps(tracker, 4, { BLOATED })
    steps(tracker, 10, { VULNERABILITY }, OTHER)
    assert.are.same({}, tracker.timers())
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 20, full = 35 } }, tracker.timers())
  end)

  it("keeps each target's timers apart", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    step(tracker, {}, OTHER)
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, CAST_ENFEEBLE)
    step(tracker, { ENFEEBLE }, OTHER)
    steps(tracker, 2, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 31, full = 35 } }, tracker.timers())
    step(tracker, { ENFEEBLE }, OTHER)
    assert.are.same({ [ENFEEBLE] = { left = 99, full = 102 } }, tracker.timers())
  end)

  it("keeps a target's timers through a tick with no target", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    step(tracker, {}, -1)
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 33, full = 35 } }, tracker.timers())
  end)

  it("finds a remembered timer for a debuff that shows up to 2 ticks after the swap back", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    step(tracker, {}, OTHER)
    steps(tracker, 2, {})
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 31, full = 35 } }, tracker.timers())
    tracker = timed()
    step(tracker, { BLOATED })
    step(tracker, {}, OTHER)
    steps(tracker, 3, {})
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 35, full = 35 } }, tracker.timers())
  end)

  it("keeps a remembered timer through the tick a debuff both targets have is hidden after the swap back", function()
    local tracker = targeteffects.tracker(varbit)
    local target = TARGET
    local function look()
      tracker.observe(target, tracker.debuffs().sprites)
    end
    -- A server tick, then its var changes, then the frame that draws them.
    local function tick(name, old, new)
      tracker.onTick(nameOf)
      look()
      if name ~= nil then
        tracker.onVar(name, old, new)
        target = name == "NPCTARGET" and new or target
      end
      look()
    end
    tick()
    tick("COMBATV2_TARGET_EFFECTS_11", 0, 0x20)
    assert.are.same({ [BLOATED] = { left = 35, full = 35 } }, tracker.timers())
    tick("NPCTARGET", TARGET, OTHER)
    tick()
    tick("NPCTARGET", OTHER, TARGET)
    tick()
    tick()
    assert.are.same({ [BLOATED] = { left = 30, full = 35 } }, tracker.timers())
  end)

  it("keeps a remembered timer when the player swaps away again before its debuff shows", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    step(tracker, {}, OTHER)
    step(tracker, {})
    step(tracker, {}, OTHER)
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 31, full = 35 } }, tracker.timers())
  end)

  it("times no debuff on return whose remembered time ran out while away", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    steps(tracker, 40, {}, OTHER)
    step(tracker, { BLOATED })
    assert.are.same({}, tracker.timers())
  end)

  it("restarts a remembered debuff that the ability just used applies on return", function()
    local tracker = timed()
    step(tracker, { BLOATED, VULNERABILITY })
    steps(tracker, 5, {}, OTHER)
    tracker.onVar("COMBATV2_JUST_USED_ABILITY", 0, CAST_ENFEEBLE)
    step(tracker, { BLOATED, VULNERABILITY, ENFEEBLE })
    assert.are.same({
      [BLOATED] = { left = 29, full = 35 },
      [VULNERABILITY] = { left = 96, full = 102 },
      [ENFEEBLE] = { left = 102, full = 102 },
    }, tracker.timers())
  end)

  it("times a remembered debuff that clears and comes back on the target as new", function()
    local tracker = timed()
    step(tracker, { BLOATED })
    steps(tracker, 5, {}, OTHER)
    step(tracker, { BLOATED })
    steps(tracker, 3, {})
    step(tracker, { BLOATED })
    assert.are.same({ [BLOATED] = { left = 35, full = 35 } }, tracker.timers())
  end)

  it("hides the old target's debuffs on the tick its target changes until their vars catch up", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_8", 0, 0x80)
    tracker.onTick(nameOf)
    assert.are.same({ SMOKE_CLOUD, BLOATED }, tracker.debuffs().sprites)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_8", 0x80, 0)
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    tracker.onTick(nameOf)
    assert.are.same({}, tracker.debuffs().sprites)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0x20, 0)
    tracker.onTick(nameOf)
    assert.are.same({}, tracker.debuffs().sprites)
  end)

  it("shows the new target's debuffs whose vars arrive with the target change", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20)
    tracker.onTick(nameOf)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0x20, 0x80)
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    tracker.onTick(nameOf)
    assert.are.same({ DEATH_MARK }, tracker.debuffs().sprites)
  end)

  it("shows a debuff both targets have a tick after the target changes", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20)
    tracker.onTick(nameOf)
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    tracker.onTick(nameOf)
    assert.are.same({}, tracker.debuffs().sprites)
    tracker.onTick(nameOf)
    assert.are.same({ BLOATED }, tracker.debuffs().sprites)
  end)

  it("times no debuff on a new target that shows on the tick after the change", function()
    local tracker = timed()
    tracker.onVar("COMBATV2_TARGET_EFFECTS_11", 0, 0x20)
    step(tracker, { BLOATED })
    tracker.onVar("NPCTARGET", TARGET, OTHER)
    for _ = 1, 2 do
      tracker.onTick(nameOf)
      tracker.observe(OTHER, tracker.debuffs().sprites)
    end
    assert.are.same({ BLOATED }, tracker.debuffs().sprites)
    assert.are.same({}, tracker.timers())
  end)

  it("seeds each target effect var from its value at load", function()
    local tracker = targeteffects.tracker(varbit)
    tracker.seed(function(name)
      if name == "COMBATV2_TARGET_EFFECTS" then
        return 0x20000000
      end
    end)
    assert.are.same({ VULNERABILITY }, tracker.debuffs().sprites)
  end)
end)
