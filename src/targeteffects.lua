-- Tracks the debuffs on the player's target from the game's target effect vars, and times the ones whose length
-- is known, for the target frame. It remembers each target's running timers, so swapping away and back keeps
-- them. Pure: main.lua feeds it var changes, server ticks, and the target and debuffs shown.
local targeteffects = {}

-- The target effect bitfields, in the order the game's target panel fills its debuff slots.
targeteffects.VARS = { "COMBATV2_TARGET_EFFECTS" }
for n = 2, 12 do
  targeteffects.VARS[n] = "COMBATV2_TARGET_EFFECTS_" .. n
end

-- Abyssal Parasite's icon, the abyssal scourge, as minus its item id, or nil when the client lacks it.
local SCOURGE = id.Obj.ABYSSALS_ABYSSAL_WHIP_NEW
local PARASITE = SCOURGE and -SCOURGE

-- The target panel varbits whose debuff sprite is known, each { varbit, sprite }, by base var then bit ascending.
targeteffects.BITS = {
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_CURSE", sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_59 },
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_VULNERABILITY", sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_63 },
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_ENFEEBLE", sprite = id.Sprite.AIF_MAGIC_STANDARD_ICONS_39 },
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_STUN_IMMUNE", sprite = id.Sprite.COMBAT_ICON_BUFF_11 },
  -- Corruption Shot.
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_RANGED_CORRUPTION",
    sprite = id.Sprite.COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT,
  },
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_STORM_SHARDS",
    sprite = id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_STORM_SHARDS,
  },
  -- Sap Magic Attack.
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_MAGIC_CURSE", sprite = id.Sprite.PRAYER_ICON_CURSES_7 },
  -- Chain and Greater Chain.
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_MAGIC_GREATER_CHAIN_PARENT",
    sprite = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN,
  },
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_MAGIC_SMOKE_CLOUD",
    sprite = id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD,
  },
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_ABYSSAL_PARASITE", sprite = PARASITE },
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_NECROMANCY_BLOATED",
    sprite = id.Sprite.BUFF_ICON_NECROMANCY_BLOATED,
  },
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_HAUNTED", sprite = id.Sprite.DEBUFF_ICON_NECROMANCY_HAUNTED },
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_DEATH_MARK", sprite = id.Sprite.BUFF_ICON_NECROMANCY_INVOKE_DEATH },
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES",
    sprite = id.Sprite.DEBUFF_ICON_NECROMANCY_SHATTERING_BONES,
  },
}

-- Debuffs the game counts stacks of, each { varbit or var, sprite }: the varbit, or the whole var, holds the count,
-- from 0 with none on.
targeteffects.COUNTS = {
  { varbit = "COMBATV2_STORM_SHARD_STACKS_TARGET", sprite = id.Sprite.COMBAT_ABILITY_ICON_CONSTITUTION_STORM_SHARDS },
  -- Base hit chance increased, from Backstab and Obliterate. It shares its icon with the black stone arrows' debuff.
  { varbit = "COMBATV2_AFFINITY_DEBUFF_STACKS", sprite = id.Sprite.COMBAT_ICON_BUFF_21 },
  {
    varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_DUNGEON_ULTHVEN_ARROW_DEBUFF",
    sprite = id.Sprite.COMBAT_ICON_BUFF_21,
  },
  { varbit = "COMBATV2_ABYSSAL_PARASITE_STACKS_TARGET", sprite = PARASITE },
  -- Evolving Toxin, from Bik arrows.
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_DINARROW_BIK_DEBUFF", sprite = id.Sprite.DEBUFF_ICON_BIK_EVOLVING_TOXIN },
  -- Punctured, from splintering arrows.
  { varbit = "COMBATV2_TARGET_SIDE_PANEL_TARGET_PUNCTURED_STACKS", sprite = id.Sprite.COMBAT_ICON_BUFF_26 },
  {
    var = "COMBATV2_TARGET_SIDE_PANEL_TARGET_SHATTERING_BONES_ARMOUR_REDUCTION",
    sprite = id.Sprite.DEBUFF_ICON_NECROMANCY_SHATTERING_BONES,
  },
}

-- A debuff one ability applies for ticks, and over more from range, and whose use again restarts it.
local function one(cause, ticks, over)
  return { ticks = ticks, causes = { [cause] = ticks }, over = over }
end

-- Target debuff lengths in ticks by sprite. ticks is the length when no cause is known. causes gives the length
-- each inflicting ability or spell applies, by name, and a use of one while the debuff is on restarts it, unless
-- keep names it. most is the longest gear makes a debuff, whose length is then learned from how long it was last on.
-- cap marks a debuff in COUNTS that each new stack renews, and is its fullest count, at which a renewal cannot be
-- seen. Debuffs that stay until the target dies, such as Haunted and Death Mark, or until spent, such as Storm Shards,
-- have no entry and show no time. over is how many ticks past its length a cast from range can leave a debuff on, for
-- which its timer holds at its last tick. Past that, or its length without one, it shows no time, since the debuff was
-- renewed unseen.
-- Each length is the one the inflicting ability or spell's own description states, in ticks of 0.6 s: "1 minute"
-- is 100 ticks, and a spell's "10 seconds" rounds to 17. A damage over time's length is its hits times their
-- spacing, as the description gives them.
targeteffects.LENGTHS = {}

-- Sets the length entry of sprite, skipped when the client lacks the sprite's name.
local function length(sprite, entry)
  if sprite ~= nil then
    targeteffects.LENGTHS[sprite] = entry
  end
end

length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_60, { -- Bound
  causes = {
    Bind = 20,
    Snare = 30,
    Entangle = 40,
    Backhand = 3,
    Impact = 3,
    ["Binding Shot"] = 16,
    Barge = 11,
    ["Greater Barge"] = 11,
    Flurry = 6,
    ["Greater Flurry"] = 6,
    Asphyxiate = 6,
    ["Rapid Fire"] = 10,
    ["Soul Strike"] = 5,
  },
  keep = { Bind = true, Snare = true, Entangle = true },
})
length(id.Sprite.COMBAT_ICON_BUFF_10, { -- Stunned
  causes = {
    Backhand = 3,
    Impact = 3,
    ["Binding Shot"] = 2,
    Flurry = 6,
    ["Greater Flurry"] = 6,
    Asphyxiate = 6,
    ["Soul Strike"] = 5,
  },
})
length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_57, { -- Confuse
  causes = { Confuse = 100, ["Smoke Rush"] = 17, ["Smoke Burst"] = 17, ["Smoke Blitz"] = 17, ["Smoke Barrage"] = 17 },
})
length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_58, { -- Weaken
  causes = {
    Weaken = 100,
    ["Shadow Rush"] = 17,
    ["Shadow Burst"] = 17,
    ["Shadow Blitz"] = 17,
    ["Shadow Barrage"] = 17,
  },
})
length(id.Sprite.COMBAT_ICON_BUFF_21, { causes = { Backstab = 100, Obliterate = 100 } }) -- Base hit chance increased
length(id.Sprite.COMBAT_ABILITY_ICON_MAGIC_COMBUST, one("Combust", 30, 4)) -- 10 hits, 3 ticks apart
length(id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CORRUPTION_BLAST, one("Corruption Blast", 10)) -- 5 hits, 2 ticks apart
length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_59, one("Curse", 100))
length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_39, one("Enfeeble", 100))
length(id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CHAIN, { ticks = 10, causes = { Chain = 10, ["Greater Chain"] = 10 } })
length(id.Sprite.SPELL_ANCIENT_MAGICKS_ICON_SMOKE_CLOUD, one("Smoke Cloud", 200))
length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_45, one("Stagger", 100))
length(id.Sprite.AIF_MAGIC_STANDARD_ICONS_63, one("Vulnerability", 100))
length(id.Sprite.AIF_ATTRIB_STRENGTH_ICONS_1_11, one("Pulverise", 50))
-- Bloated: the description gives 10 hits 3 ticks apart, but the bit shows on the tick Bloat is cast and clears
-- 35 ticks later at close range, a few more from further off. The shorter measured length keeps the countdown
-- from outlasting the icon.
length(id.Sprite.BUFF_ICON_NECROMANCY_BLOATED, one("Bloat", 35, 4))
length(id.Sprite.COMBAT_ABILITY_ICON_RANGED_CORRUPTION_SHOT, one("Corruption Shot", 10)) -- 5 hits, 2 ticks apart
length(id.Sprite.SWORLDS_ICON_01_EXPLOSIVE_72PX, { ticks = 18 }) -- Soulfire: 6 burns, 3 ticks apart

-- Dismember and its two recasts, each a bleed of its own: 8 hits 2 ticks apart, 6 hits 3 apart and 6 hits 4 apart.
-- A Strength cape or a masterwork spear adds hits to the first.
length(id.Sprite.COMBAT_ABILITY_ICON_MELEE_DISMEMBER, { ticks = 16, causes = { Dismember = 16 }, most = 30 })
length(id.Sprite.COMBAT_ABILITY_ICON_MELEE_SLAUGHTER, { ticks = 18, causes = { Slaughter = 18 }, most = 30 })
length(id.Sprite.COMBAT_ABILITY_ICON_MELEE_MASSACRE, { ticks = 24, causes = { Massacre = 24 }, most = 36 })
-- Debilitate lasts longer the higher the shield's level.
length(id.Sprite.AIF_ATTRIB_DEFENCE_ICONS_1_7, { ticks = 13, causes = { Debilitate = 13 }, most = 25 })
length(id.Sprite.COMBAT_ICON_BUFF_26, { ticks = 50, cap = 250 }) -- Punctured
length(id.Sprite.DEBUFF_ICON_BIK_EVOLVING_TOXIN, { ticks = 50, cap = 150 })
length(PARASITE, { ticks = 15, cap = 50 })

-- Ticks after a debuff shows within which the ability named as just used is the one that applied it. A spell's
-- name arrives a tick after its debuff.
local CAUSE_WINDOW = 2

-- Ticks after a target change within which a debuff the tracker remembers on that target takes its remembered
-- timer when it shows, so a debuff var arriving after the target changes still finds it.
local RECALL_WINDOW = 2

-- The entries of list, BITS or COUNTS, as { base, mask, sprite } in its order, without those the client lacks.
-- varbit(name) gives a varbit's { base, mask }, the base var's name and the bits it covers, or nil when the client
-- lacks it.
local function known(list, varbit)
  local out = {}
  for _, each in ipairs(list) do
    local found = each.var and { base = each.var, mask = 0xFFFFFFFF } or varbit(each.varbit)
    if found ~= nil and each.sprite ~= nil then
      out[#out + 1] = { base = found.base, mask = found.mask, sprite = each.sprite }
    end
  end
  return out
end

-- A var value as an unsigned 32-bit integer; the game sends the top bit as a negative number.
local function unsigned(value)
  return (math.type(value) == "integer" and value or 0) & 0xFFFFFFFF
end

-- Returns a tracker of the target's debuffs and their timers. varbit is src/adapter's varbit, which names the
-- bits of the target effect vars.
function targeteffects.tracker(varbit)
  local bits = known(targeteffects.BITS, varbit)
  local counts = known(targeteffects.COUNTS, varbit)
  -- Whether a sprite's debuff has a bit of its own in BITS, by sprite.
  local hasBit = {}
  for _, bit in ipairs(bits) do
    hasBit[bit.sprite] = true
  end
  -- The value of each var the debuffs are read from, by name.
  local values = {}
  for _, name in ipairs(targeteffects.VARS) do
    values[name] = 0
  end
  for _, count in ipairs(counts) do
    values[count.base] = 0
  end
  local result = nil
  local tick = 0
  -- Shown debuffs by sprite as { start, ticks, timed }: the tick each showed or was renewed, its length, nil while
  -- untimed, and whether start is when it was applied rather than first seen.
  local shown = {}
  local count = 0
  -- The length learned for each debuff with a most in LENGTHS, by sprite, how long each last ran, and the counts last
  -- observed.
  local learned = {}
  local ran = {}
  local counted = nil
  -- Whether the next observe sees newly applied debuffs, rather than ones already on.
  local primed = false
  -- The struct of a just-used ability not yet named with the tick it was used on, and the last name read with its tick.
  local pending, pendingTick = nil, 0
  local lastName, lastTick = nil, nil
  local timers = nil
  local running = false
  -- The target the shown debuffs are on, the running timers of the targets left by target as { [sprite] = entry },
  -- and the timers remembered on the current target with the tick it was taken.
  local target = nil
  local remembered = {}
  local recalled = nil
  local recalledAt = 0
  -- The target effect vars changed since the last tick, whether NPCTARGET changed with them, and the vars left
  -- out of debuffs() this tick because they may still hold the old target's.
  local arrived = {}
  local retargeted = false
  local stale = nil

  local tracker = {}

  -- Takes every var change.
  function tracker.onVar(name, old, new)
    if name == "COMBATV2_JUST_USED_ABILITY" then
      pending, pendingTick = new, tick
    elseif name == "NPCTARGET" then
      if old ~= new then
        retargeted = true
      end
    elseif values[name] ~= nil then
      local value = unsigned(new)
      if values[name] ~= value then
        values[name] = value
        arrived[name] = true
        result = nil
      end
    end
  end

  -- Takes read(name) returning a var's value at load.
  function tracker.seed(read)
    for name in pairs(values) do
      values[name] = unsigned(read(name))
    end
    result = nil
  end

  -- Applies a use of the ability called name to the debuffs shown: it sets the length of one it just applied,
  -- and restarts one already on, unless it keeps it.
  local function used(name)
    for sprite, entry in pairs(shown) do
      local def = targeteffects.LENGTHS[sprite]
      local ticks = def and def.causes and def.causes[name]
      if ticks ~= nil then
        ticks = learned[sprite] or ticks
        entry.timed = true
        if tick - entry.start <= CAUSE_WINDOW then
          entry.ticks = ticks
        elseif not (def.keep and def.keep[name]) then
          entry.start = pendingTick
          entry.ticks = ticks
        end
        timers = nil
      end
    end
  end

  -- Runs first each server tick. nameOf(struct) returns { name } for a just-used ability's struct, read once per use.
  function tracker.onTick(nameOf)
    tick = tick + 1
    if stale ~= nil then
      stale = nil
      result = nil
    end
    if retargeted then
      stale = {}
      for name in pairs(values) do
        stale[name] = not arrived[name]
      end
      retargeted = false
      result = nil
    end
    for name in pairs(arrived) do
      arrived[name] = nil
    end
    if running then
      timers = nil
    end
    if pending ~= nil then
      local found = nameOf(pending)
      pending = nil
      if found ~= nil and found.name ~= nil then
        lastName, lastTick = found.name, tick
        used(found.name)
      end
    end
  end

  -- Whether entry's timer has time left.
  local function hasTime(entry)
    return entry.ticks ~= nil and entry.ticks - (tick - entry.start) > 0
  end

  -- Remembers the shown debuffs' running timers on the target being left, and forgets each target whose timers
  -- have all run out.
  local function leave()
    for uid, entries in pairs(remembered) do
      for sprite, entry in pairs(entries) do
        if not hasTime(entry) then
          entries[sprite] = nil
        end
      end
      if next(entries) == nil then
        remembered[uid] = nil
      end
    end
    local entries = nil
    for sprite, entry in pairs(shown) do
      if hasTime(entry) then
        entries = entries or {}
        entries[sprite] = entry
      end
    end
    -- A remembered timer whose debuff has not shown yet since the target came back stays remembered.
    for sprite, entry in pairs(recalled or {}) do
      if hasTime(entry) then
        entries = entries or {}
        entries[sprite] = entries[sprite] or entry
      end
    end
    if target ~= nil and entries ~= nil then
      remembered[target] = entries
    end
  end

  -- A newly shown debuff's entry. Its length comes from the ability just used when that applies it, or else its
  -- remembered timer on this target, or else its own, except right after load or a target change, when it may
  -- have been on already.
  local function applied(sprite)
    local def = targeteffects.LENGTHS[sprite]
    local ticks = nil
    if def ~= nil and lastName ~= nil and tick - lastTick <= CAUSE_WINDOW and def.causes then
      ticks = def.causes[lastName]
    end
    -- It stays recalled, since a debuff both targets have shows, hides for a tick and shows again on a swap.
    local entry = recalled ~= nil and recalled[sprite] or nil
    if ticks == nil and entry ~= nil and hasTime(entry) then
      return entry
    end
    if ticks == nil and def ~= nil and primed then
      ticks = def.ticks
    end
    if ticks ~= nil then
      ticks = learned[sprite] or ticks
    end
    return { start = tick, ticks = ticks, timed = ticks ~= nil }
  end

  -- Learns the length of a debuff that just cleared from how long it was on, when that is one gear can give it: less is
  -- a debuff cut short, and more a renewal that went unseen. A shorter length than the one known counts once two in a
  -- row ran for it, since the target dying ends a debuff early.
  local function cleared(sprite, entry)
    local def = targeteffects.LENGTHS[sprite]
    local lasted = tick - entry.start
    if entry.timed and def.most ~= nil and lasted >= def.ticks and lasted <= def.most then
      if lasted >= (learned[sprite] or 0) or lasted == ran[sprite] then
        learned[sprite] = lasted
      end
      ran[sprite] = lasted
    end
  end

  -- Restarts each shown debuff that a new stack renews and whose count rose. At its cap it shows no time, as the next
  -- hit renews it without a change to see.
  local function renew()
    local stacks = tracker.debuffs().stacks
    if stacks == counted then
      return
    end
    for sprite, held in pairs(stacks) do
      local entry, def = shown[sprite], targeteffects.LENGTHS[sprite]
      if primed and entry ~= nil and def ~= nil and def.cap ~= nil and held > (counted[sprite] or 0) then
        entry.start, entry.ticks = tick, held < def.cap and def.ticks or nil
        timers = nil
      end
    end
    counted = stacks
  end

  -- Runs each server tick after onTick, with the NPCTARGET read and the debuffs the target frame shows. Only debuffs
  -- seen on a target are known: one applied or renewed while the player looks at another keeps its old timer.
  function tracker.observe(uid, sprites)
    if uid ~= target then
      leave()
      target = uid
      recalled = remembered[uid]
      remembered[uid] = nil
      recalledAt = tick
      shown = {}
      count = 0
      primed = false
      timers = nil
    elseif recalled ~= nil and tick - recalledAt > RECALL_WINDOW then
      recalled = nil
    end
    local same = #sprites == count
    for _, sprite in ipairs(sprites) do
      if shown[sprite] == nil then
        same = false
      end
    end
    if not same then
      local now = {}
      for _, sprite in ipairs(sprites) do
        if shown[sprite] == nil then
          now[sprite] = applied(sprite)
        else
          now[sprite] = shown[sprite]
        end
      end
      for sprite, entry in pairs(shown) do
        if now[sprite] == nil then
          cleared(sprite, entry)
        end
      end
      shown = now
      count = #sprites
      timers = nil
    end
    renew()
    -- A debuff left out on the tick the target changed may have been on already when it shows next tick.
    primed = stale == nil
  end

  -- Whether the debuffs last observed are sure to be all the target's own. For a tick after it changes they may still
  -- be the old target's, or leave out one that both have.
  function tracker.settled()
    return tick - recalledAt > 1
  end

  -- { [sprite] = { left, full } } in ticks for each timed debuff shown since it was applied, the same table until a
  -- tick passes with one running or the shown debuffs change.
  function tracker.timers()
    if timers == nil then
      timers = {}
      running = false
      for sprite, entry in pairs(shown) do
        if entry.ticks ~= nil then
          local left = entry.ticks - (tick - entry.start)
          if left > -(targeteffects.LENGTHS[sprite].over or 0) then
            timers[sprite] = { left = math.max(left, 1), full = entry.ticks }
            running = true
          else
            entry.ticks = nil
          end
        end
      end
    end
    return timers
  end

  -- The value of var name, or 0 while it may still be the old target's.
  local function current(name)
    return (stale == nil or not stale[name]) and values[name] or 0
  end

  -- { sprites, stacks, known, complete }: the sprites of the known set bits in target panel order, the count of each
  -- debuff in COUNTS on the target as { [sprite] = count }, every sprite with a known bit as { [sprite] = true }, and
  -- whether every set bit is known, the same table until a target effect var changes or a tick passes after a target
  -- change. Two debuffs that share an icon cannot be told apart, so neither has a count while both are on.
  function tracker.debuffs()
    if result == nil then
      result = { sprites = {}, stacks = {}, known = hasBit, complete = true }
      local rest = {}
      for _, name in ipairs(targeteffects.VARS) do
        rest[name] = current(name)
      end
      for _, bit in ipairs(bits) do
        if rest[bit.base] & bit.mask ~= 0 then
          result.sprites[#result.sprites + 1] = bit.sprite
          rest[bit.base] = rest[bit.base] & ~bit.mask
        end
      end
      local stacks = result.stacks
      for _, stack in ipairs(counts) do
        -- A mask's lowest bit is where its count starts.
        local held = (current(stack.base) & stack.mask) // (stack.mask & -stack.mask)
        if held > 0 then
          stacks[stack.sprite] = stacks[stack.sprite] == nil and held or nil
        end
        if hasBit[stack.sprite] and rest[stack.base] ~= nil then
          rest[stack.base] = rest[stack.base] & ~stack.mask
        end
      end
      for _, name in ipairs(targeteffects.VARS) do
        result.complete = result.complete and rest[name] == 0
      end
    end
    return result
  end

  return tracker
end

return targeteffects
