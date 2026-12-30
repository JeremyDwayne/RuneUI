-- Tracks the debuffs on the player's target from the game's target effect vars, and times the ones whose length
-- is known, for the target frame. It remembers each target's running timers, so swapping away and back keeps
-- them. Pure: src/hud/combathud feeds it var changes, server ticks, and the target and debuffs shown.
local debuffs = require("src/data/debuffs")
local targetbits = require("src/track/targetbits")

local targeteffects = {}

local NONE = {}

-- The src/data/debuffs row of each debuff with a length, by sprite, and those rows an item's throw applies.
local TIMED, THROWN = {}, {}
for _, debuff in ipairs(debuffs) do
  if debuff.ticks ~= nil or debuff.causes ~= nil then
    TIMED[debuff.sprite] = debuff
  end
  if debuff.item ~= nil then
    THROWN[#THROWN + 1] = debuff
  end
end

-- How long the ability or spell called name sets a TIMED row's debuff for, in ticks, or nil for one that does not.
local function lengthFrom(def, name)
  return def.causes and def.causes[name] or def.cause == name and def.ticks or nil
end

-- Ticks between a debuff showing and a use, either first, within which that use is what applied it. A spell's name
-- arrives a tick after its debuff, and a thrown item takes a tick or more to land. A bomb's counts from when its cloud
-- clears, since it applies the debuff until then.
local CAUSE_WINDOW = 2

-- Ticks past its length that a debuff still on holds its last tick for, as one cast from range outlasts it. One on for
-- longer was renewed unseen, and shows no time.
local HOLD = 4

-- Ticks after a target change within which a debuff the tracker remembers on that target takes its remembered
-- timer when it shows, so a debuff var arriving after the target changes still finds it.
local RECALL_WINDOW = 2

-- Returns a tracker of the target's debuffs and their timers. varbit is src/game/adapter's varbit, which names the
-- bits of the target effect vars.
function targeteffects.tracker(varbit)
  local bits = targetbits.tracker(varbit)
  local tick = 0
  -- Shown debuffs by sprite as { start, ticks, timed }: the tick each showed or was renewed, ahead of this one while a
  -- bomb's cloud renews it, its length, nil while untimed, and whether start is when it was applied rather than first
  -- seen.
  local shown = {}
  local count = 0
  -- The length learned for each debuff with a most, by sprite, how long each last ran, and the counts last observed.
  local learned = {}
  local ran = {}
  local counted = nil
  -- Whether the next observe sees newly applied debuffs, rather than ones already on.
  local primed = false
  -- The struct of a just-used ability not yet named with the tick it was used on, and the causes that applied a debuff
  -- within the last CAUSE_WINDOW ticks as { name, tick, at }, latest first, with at as used takes it.
  local pending, pendingTick = nil, 0
  local recent = {}
  -- How many of each THROWN row's item the backpack last held, by item.
  local packed = {}
  local timers = nil
  local running = false
  -- The target the shown debuffs are on, the running timers of the targets left by target as { [sprite] = entry },
  -- and the timers remembered on the current target with the tick it was taken.
  local target = nil
  local remembered = {}
  local recalled = nil
  local recalledAt = 0
  local tracker = { seed = bits.seed, debuffs = bits.read }

  -- Takes every var change.
  function tracker.onVar(name, old, new)
    if name == "COMBATV2_JUST_USED_ABILITY" then
      pending, pendingTick = new, tick
    else
      bits.onVar(name, old, new)
    end
  end

  -- Applies a use of the ability or spell called name, or of an item that does as it does, to the debuffs shown: it
  -- sets the length of one it just applied, and restarts one already on, unless it keeps it. at is the last tick the
  -- use applies a debuff on, which a bomb's cloud puts ahead of this one.
  local function used(name, at)
    table.insert(recent, 1, { name = name, tick = tick, at = at })
    for sprite, entry in pairs(shown) do
      local def = TIMED[sprite]
      local ticks = def and lengthFrom(def, name)
      if ticks ~= nil then
        ticks = learned[sprite] or ticks
        entry.timed = true
        if at <= tick and tick - entry.start <= CAUSE_WINDOW then
          entry.ticks = ticks
        elseif not (def.keep and def.keep[name]) then
          entry.start = at
          entry.ticks = ticks
        end
        timers = nil
      end
    end
  end

  -- Runs first each server tick. nameOf(struct) returns { name } for a just-used ability's struct, read once per use.
  function tracker.onTick(nameOf)
    tick = tick + 1
    bits.onTick()
    if running then
      timers = nil
    end
    for i = #recent, 1, -1 do
      if tick - math.max(recent[i].tick, recent[i].at) > CAUSE_WINDOW then
        table.remove(recent, i)
      end
    end
    if pending ~= nil then
      local found = nameOf(pending)
      pending = nil
      if found ~= nil and found.name ~= nil then
        used(found.name, pendingTick)
      end
    end
  end

  -- Runs each server tick after onTick, with packCount(item) giving how many of an item the backpack holds, or nil
  -- while it does not read. One fewer is one thrown at the target, as the game names no just-used ability for a throw.
  function tracker.onPack(packCount)
    for _, debuff in ipairs(THROWN) do
      local now = packCount(debuff.item)
      if now ~= nil then
        if packed[debuff.item] == now + 1 then
          used(debuff.cause, tick + debuff.cloud)
        end
        packed[debuff.item] = now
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

  -- A newly shown debuff's entry. Its length comes from the latest use just made that applies it, and a bomb's runs
  -- from when its cloud clears, which may be before the target was picked. Without one it is its remembered timer on
  -- this target, or else its own length, except right after load or a target change, when it may have been on already.
  local function applied(sprite)
    local def = TIMED[sprite]
    for _, use in ipairs(def and recent or NONE) do
      local ticks = lengthFrom(def, use.name)
      if ticks ~= nil then
        local start = use.at > use.tick and use.at or tick
        return { start = start, ticks = learned[sprite] or ticks, timed = true }
      end
    end
    -- It stays recalled, since a debuff both targets have shows, hides for a tick and shows again on a swap.
    local entry = recalled and recalled[sprite]
    if entry and hasTime(entry) then
      return entry
    end
    local ticks = def and primed and def.ticks or nil
    return { start = tick, ticks = ticks and learned[sprite] or ticks, timed = ticks ~= nil }
  end

  -- Learns the length of a debuff that just cleared from how long it was on, when that is one gear can give it: less
  -- is a debuff cut short, and more a renewal that went unseen. A shorter length than the one known counts once two
  -- in a row ran for it, since the target dying ends a debuff early.
  local function cleared(sprite, entry)
    local def = TIMED[sprite]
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
    local stacks = bits.read().stacks
    if stacks == counted then
      return
    end
    for sprite, now in pairs(stacks) do
      local entry, def = shown[sprite], TIMED[sprite]
      if primed and entry ~= nil and def ~= nil and def.cap ~= nil and now > (counted[sprite] or 0) then
        entry.start, entry.ticks = tick, now < def.cap and def.ticks or nil
        timers = nil
      end
    end
    counted = stacks
  end

  -- Runs each server tick after onTick, with the NPCTARGET read and the debuffs the target frame shows. Only debuffs
  -- seen on a target are known: one applied or renewed while the player looks at another keeps its old timer.
  function tracker.observe(targetID, sprites)
    if targetID ~= target then
      leave()
      target = targetID
      recalled = remembered[targetID]
      remembered[targetID] = nil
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
          -- One that both targets have hides for a tick after a swap.
          if bits.stale() then
            recalled = recalled or {}
            recalled[sprite] = entry
          end
        end
      end
      shown = now
      count = #sprites
      timers = nil
    end
    renew()
    -- A debuff left out on the tick the target changed may have been on already when it shows next tick.
    primed = not bits.stale()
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
          local left = entry.ticks - math.max(tick - entry.start, 0)
          if left > -HOLD then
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

  return tracker
end

return targeteffects
