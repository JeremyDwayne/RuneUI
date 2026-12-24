-- Reads the debuffs on the player's target from the game's target effect vars, each a bit or a count in one. Pure:
-- src/track/targeteffects feeds it var changes and server ticks, and times what it finds.
local debuffs = require("src/data/debuffs")
local util = require("src/lib/util")

local targetbits = {}

-- The target effect bitfields, in the order the game's target panel fills its debuff slots.
local VARS = { "COMBATV2_TARGET_EFFECTS" }
for n = 2, 12 do
  VARS[n] = "COMBATV2_TARGET_EFFECTS_" .. n
end

-- A var value as an unsigned 32-bit integer; the game sends the top bit as a negative number.
local function unsigned(value)
  return (math.type(value) == "integer" and value or 0) & 0xFFFFFFFF
end

-- The debuffs with a bit of their own, in the order the target panel shows them, and those with a count, both lists
-- of { base, mask, sprite, slot } without those the client lacks. varbit is as targeteffects.tracker takes it.
local function reads(varbit)
  local bits, counts = {}, {}
  local function add(list, found, sprite)
    if found ~= nil then
      local slot = (util.indexOf(VARS, found.base) or 0) << 32 | found.mask & 0xFFFFFFFF
      list[#list + 1] = { base = found.base, mask = found.mask, sprite = sprite, slot = slot }
    end
  end
  for _, debuff in ipairs(debuffs) do
    add(bits, debuff.varbit and varbit(debuff.varbit), debuff.sprite)
    add(counts, debuff.count and varbit(debuff.count), debuff.sprite)
    add(counts, debuff.countVar and { base = debuff.countVar, mask = 0xFFFFFFFF }, debuff.sprite)
  end
  table.sort(bits, function(a, b)
    return a.slot < b.slot
  end)
  return bits, counts
end

-- Returns a reader of the target's debuffs. varbit is src/game/adapter's varbit, which names the bits of the vars.
function targetbits.tracker(varbit)
  local bits, counts = reads(varbit)
  -- Whether a sprite's debuff has a bit of its own, by sprite.
  local hasBit = {}
  for _, bit in ipairs(bits) do
    hasBit[bit.sprite] = true
  end
  -- The value of each var the debuffs are read from, by name.
  local values = {}
  for _, name in ipairs(VARS) do
    values[name] = 0
  end
  for _, count in ipairs(counts) do
    values[count.base] = 0
  end
  local result = nil
  -- The target effect vars changed since the last tick, whether NPCTARGET changed with them, and the vars left
  -- out of debuffs() this tick because they may still hold the old target's.
  local arrived = {}
  local retargeted = false
  local stale = nil

  local tracker = {}

  -- Takes every var change but the just-used ability's.
  function tracker.onVar(name, old, new)
    if name == "NPCTARGET" then
      retargeted = retargeted or old ~= new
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

  -- Runs first each server tick.
  function tracker.onTick()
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
  end

  -- Whether some vars are left out this tick, as they may still hold the old target's.
  function tracker.stale()
    return stale ~= nil
  end

  -- The value of var name, or 0 while it may still be the old target's.
  local function current(name)
    return (stale == nil or not stale[name]) and values[name] or 0
  end

  -- { sprites, stacks, known, complete }: the sprites of the known set bits in target panel order, the count of each
  -- counted debuff on the target as { [sprite] = count }, every sprite with a known bit as { [sprite] = true }, and
  -- whether every set bit is known, the same table until a target effect var changes or a tick passes after a target
  -- change. Two debuffs that share an icon cannot be told apart, so neither has a count while both are on.
  function tracker.read()
    if result == nil then
      result = { sprites = {}, stacks = {}, known = hasBit, complete = true }
      local rest = {}
      for _, name in ipairs(VARS) do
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
        local count = (current(stack.base) & stack.mask) // (stack.mask & -stack.mask)
        if count > 0 then
          stacks[stack.sprite] = stacks[stack.sprite] == nil and count or nil
        end
        if hasBit[stack.sprite] and rest[stack.base] ~= nil then
          rest[stack.base] = rest[stack.base] & ~stack.mask
        end
      end
      for _, name in ipairs(VARS) do
        result.complete = result.complete and rest[name] == 0
      end
    end
    return result
  end

  return tracker
end

return targetbits
