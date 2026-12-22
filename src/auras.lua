-- Tracks buffs and debuffs from the native bars' slot labels and builds the four aura rows.
-- Pure: main.lua feeds it src/adapter's slot reads once per server tick.
local families = require("src/families")
local spirits = require("src/spirits")
local util = require("src/util")

local auras = {}

-- Buffs with a first time left of at most this many seconds default to the combat row.
local COMBAT_SECONDS = 60
local BONE_SHIELD = id.Sprite.BUFF_ICON_NECROMANCY_BONE_SHIELD
-- The icon a weapon passive's buff counts up under, which names it in every setting, by the icon the game swaps in at
-- full stacks.
local STACKING = {}
local function swaps(ready, stacking)
  if ready ~= nil then
    STACKING[ready] = stacking
  end
end
-- The Omni guard's Death Spark and the Devourer's Guard's Soul Reave.
swaps(
  id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95,
  id.Sprite.BUFF_ICON_NECROMANCY_NECRO_RASIAL_ARMGUARD_T95_INACTIVE
)
swaps(
  id.Sprite.BUFF_ICON_NECROMANCY_NECRO_DEVOURER_ARMGUARD_T95,
  id.Sprite.BUFF_ICON_NECROMANCY_NECRO_DEVOURER_ARMGUARD_T95_INACTIVE
)
local MAX_ICONS = 10
-- The buff order read while filters leave running buffs out of the rows.
local NO_ORDER = {}
-- Time is kept in tenths of a second, so a 0.6 s server tick is a whole number.
local TICK = 6
local UNITS = { m = 60, h = 3600 }
-- An icon is highlighted in the last 10% of its full length, no sooner than its last 30 seconds and no later than its
-- last 3, or its last 5 for a debuff on the target, which leaves time for a queued ability and the one that renews it.
local SOONEST = 30
local LATEST = 3
local TARGET_LATEST = 5
-- The tracker for the four spirits is highlighted sooner, with time left to conjure them again.
local ARMY = spirits.ARMY
local ARMY_SECONDS = 10
-- A seconds label unchanged for this many ticks after it first shows is a count, such as stacks, not a timer.
local COUNT_REPEATS = 3

-- A slot label such as "20<br>(5)", "20(5)", "6m" or "47%" as { seconds, low, text, stacks }: the most and
-- least time left the label can mean. The bars show seconds up to 60 and whole minutes above, so "6m" means
-- 360 to 419 seconds. A label with no timer, such as a percent, a count or an empty one, reads {}.
function auras.parse(label)
  if type(label) ~= "string" then
    return {}
  end
  local n, unit, rest = label:match("^(%d+)([mh]?)(.*)$")
  local stacks = rest and (rest:match("^<br>%((%d+)%)$") or rest:match("^%((%d+)%)$"))
  if n == nil or (rest ~= "" and stacks == nil) then
    return {}
  end
  local size = UNITS[unit]
  if size == nil then
    return { seconds = tonumber(n), low = tonumber(n) - 1, text = n, stacks = stacks }
  end
  return { seconds = tonumber(n) * size + size - 1, low = tonumber(n) * size, text = n .. unit, stacks = stacks }
end

-- Whether an aura with left of full to go, in tenths of a second, is highlighted, by latest seconds from its end.
local function nearEnd(left, full, latest)
  return left <= math.max(latest * 10, math.min(SOONEST * 10, full / 10))
end

-- What to say of a buff or debuff kept up, from its model or nil: "missing" while it, or one of the spirits, is not up,
-- "ending" near its end, else "on".
function auras.upkeep(model)
  if model == nil or model.missing then
    return "missing"
  end
  if model.highlight then
    return "ending"
  end
  return model.partial and "missing" or "on"
end

-- The row a buff joins when first seen: "upkeep" for Bone Shield, which is kept on rather than timed, else
-- "combat" or "upkeep" by its time left, or "hidden" when it has no timer.
local function category(sprite, seconds)
  if sprite == BONE_SHIELD then
    return "upkeep"
  end
  if seconds == nil then
    return "hidden"
  end
  return seconds <= COMBAT_SECONDS and "combat" or "upkeep"
end

-- The aura row each buff category shows in; hidden buffs show in none.
local ROWS = { combat = "combatBuffs", upkeep = "upkeepBuffs" }

-- Returns a tracker. onTick takes { buffs, debuffs }, each a list of { sprite, label } in bar order, once
-- per server tick, and returns the buffs it saw appear as { sprite, category }. rows builds the display
-- models.
function auras.tracker()
  -- Per bar, { [sprite] = state } for every aura on it last tick, and the sprites in bar order.
  local bars = { buffs = { states = {}, order = {} }, debuffs = { states = {}, order = {} } }

  -- Moves state to what label shows: a new time replaces the count, raising full when it is the longest seen,
  -- and an unchanged label counts down a tick, no further than the least time the label can mean. A seconds
  -- label that holds for COUNT_REPEATS ticks marks the aura a count for good, and fell marks a time that dropped.
  local function follow(state, label)
    if label == state.label then
      state.still = state.still + 1
      if state.still >= COUNT_REPEATS and state.seconds ~= nil and state.low == state.seconds - 1 then
        state.count = true
      end
      if state.left ~= nil then
        state.left = math.max(state.left - TICK, state.low * 10)
      end
      return
    end
    local parsed = auras.parse(label)
    if parsed.seconds ~= nil and state.seconds ~= nil and parsed.seconds < state.seconds then
      state.fell = true
    end
    state.label = label
    state.text = parsed.text
    state.stacks = parsed.stacks
    state.still = 0
    if parsed.seconds == nil then
      state.seconds = nil
      state.left = nil
      return
    end
    local left = parsed.seconds * 10
    state.full = math.max(state.full or 0, left)
    state.seconds = parsed.seconds
    state.low = parsed.low
    state.left = left
  end

  local function update(bar, reads, appeared)
    local states = {}
    local order = {}
    for _, read in ipairs(reads) do
      local sprite = STACKING[read.sprite] or read.sprite
      local state = states[sprite]
      if state == nil then
        state = bar.states[sprite]
        if state == nil then
          state = { sprite = sprite, still = 0 }
          follow(state, read.label)
          state.category = category(state.sprite, state.seconds)
          if appeared ~= nil then
            appeared[#appeared + 1] = { sprite = sprite, category = state.category }
          end
        else
          follow(state, read.label)
        end
        state.icon = sprite ~= read.sprite and read.sprite or nil
        states[sprite] = state
        order[#order + 1] = sprite
      end
    end
    bar.states = states
    bar.order = order
  end

  local tracker = {}

  function tracker.onTick(reads)
    local appeared = {}
    update(bars.buffs, reads.buffs, appeared)
    update(bars.debuffs, reads.debuffs)
    return appeared
  end

  -- { sprite, text, stacks, left, full, floor, fill, highlight } for state. left and full are seconds, full the
  -- longest time left seen since the aura appeared, and floor the least the label can mean, which left stops at until
  -- the label changes. A buff with no timer, or a count, has only sprite, text and stacks. Only a time seen falling is
  -- highlighted. icon is the sprite to draw when the game shows another than the one that names the buff.
  local function model(state)
    local m = { sprite = state.sprite, icon = state.icon, text = state.text, stacks = state.stacks, highlight = false }
    if state.left ~= nil and not state.count then
      m.left = state.left / 10
      m.full = state.full / 10
      m.floor = state.low
      m.fill = state.full > 0 and state.left / state.full or 0
      m.highlight = state.fell == true and nearEnd(state.left, state.full, LATEST)
    end
    return m
  end

  -- How many spirits the player can conjure.
  local conjures = #spirits.LIST
  function tracker.setConjures(n)
    conjures = n
  end

  -- One model for the spirits up, or nil with none: the shortest time left among them, how many of the player's are up
  -- as stacks, such as "3/4", and partial while one is not.
  local function armyModel()
    local up, soonest = 0, nil
    for _, spirit in ipairs(spirits.LIST) do
      local state = bars.buffs.states[spirit.buff]
      if state ~= nil then
        up = up + 1
        if soonest == nil or state.left ~= nil and (soonest.left == nil or state.left < soonest.left) then
          soonest = state
        end
      end
    end
    if soonest == nil then
      return nil
    end
    local m = model(soonest)
    local all = math.max(up, conjures)
    m.sprite, m.icon, m.stacks, m.partial = ARMY, nil, up .. "/" .. all, up < all
    m.highlight = m.left ~= nil and m.left <= ARMY_SECONDS
    return m
  end

  -- The model of the buff on the game's buff bar under sprite, as rows gives it, or nil while none shows. The icon of
  -- the ability that conjures every spirit gives the one model for those up.
  function tracker.buff(sprite)
    if sprite == ARMY then
      return armyModel()
    end
    local state = bars.buffs.states[sprite]
    return state and model(state)
  end

  -- The model of the debuff on the game's debuff bar under sprite, as tracker.buff gives a buff's, with kind "player".
  function tracker.debuff(sprite)
    local state = bars.debuffs.states[sprite]
    local m = state and model(state)
    if m then
      m.kind = "player"
    end
    return m
  end

  -- A target debuff's model from its timer, { left, full } in ticks, labelled as the game's bars label a time:
  -- whole seconds rounded up to 60, whole minutes above.
  local function timedModel(sprite, timer)
    local left = timer.left * TICK
    local full = timer.full * TICK
    local seconds = (left + 9) // 10
    return {
      sprite = sprite,
      text = seconds <= 60 and tostring(seconds) or (seconds // 60 .. "m"),
      left = left / 10,
      full = full / 10,
      fill = left / full,
      highlight = nearEnd(left, full, TARGET_LATEST),
    }
  end

  -- The model of target debuff sprite, with its time and count when timers and stacks, as tracker.rows takes them,
  -- have one.
  local function targetModel(sprite, timers, stacks)
    local timer = timers and timers[sprite]
    local m = timer and timedModel(sprite, timer) or { sprite = sprite }
    local held = stacks and stacks[sprite]
    m.stacks = held and tostring(held)
    return m
  end

  -- The model of the debuff under sprite on the target, with kind "target", or nil while targetDebuffs, the debuffs on
  -- it, lacks it.
  function tracker.targetDebuff(sprite, targetDebuffs, timers, stacks)
    if util.indexOf(targetDebuffs, sprite) == nil then
      return nil
    end
    local m = targetModel(sprite, timers, stacks)
    m.kind = "target"
    return m
  end

  -- Sorts row's models by rank, a { [sprite] = position } map, keeping the row's order among unranked ones,
  -- then drops all but the first MAX_ICONS.
  local function finish(row, rank)
    if #row < 2 then
      return
    end
    local at = {}
    for i, m in ipairs(row) do
      at[m] = i
    end
    local huge = math.huge
    table.sort(row, function(a, b)
      local ra = rank[a.sprite] or huge
      local rb = rank[b.sprite] or huge
      if ra ~= rb then
        return ra < rb
      end
      return at[a] < at[b]
    end)
    for i = #row, MAX_ICONS + 1, -1 do
      row[i] = nil
    end
  end

  -- categories: { [tostring(sprite)] = "combat" | "upkeep" | "hidden" } from settings; a buff missing from it
  -- goes where its first time left put it. targetDebuffs: target debuff sprites. filters: { tracked(kind,
  -- sprite), shows(kind, sprite), keepUp, rank(kind) }, where tracked says whether the "target" or
  -- "player" debuff row shows a sprite, shows whether a "buffs", "target" or "player" icon shows with the weapon
  -- worn, keepUp is settings' { [tostring(sprite)] = true }, and rank returns the "buffs", "target" or "player"
  -- sorted order as { [sprite] = position }. Returns { targetDebuffs, playerDebuffs, upkeepBuffs,
  -- combatBuffs }, keyed by HUD element, each a list of up to 10 models in rank order, with unranked icons
  -- after in bar order. timers: { [sprite] = { left, full } } in ticks for the target debuffs with a time;
  -- the rest carry only their sprite. stacks: { [sprite] = count } for those the game counts. Each Keep up
  -- upkeep buff missing from the bar joins the upkeep row as { sprite, missing = true }. filters may add
  -- missing, settings' { families }, and seen, settings' { [family] = member }: each family listed that has
  -- been seen and has no member on the bar joins the upkeep row
  -- the same way under a member seen, whichever row the member shows in while running, since a buff with no timer
  -- such as a charge count starts hidden. filters.buffs false leaves the running buffs out of both buff rows,
  -- keeping the missing tiles. While categories files the army icon in a row, one model for the spirits joins it in
  -- place of theirs.
  function tracker.rows(categories, targetDebuffs, filters, timers, stacks)
    local rows = { targetDebuffs = {}, playerDebuffs = {}, upkeepBuffs = {}, combatBuffs = {} }
    for _, sprite in ipairs(targetDebuffs) do
      if filters.tracked("target", sprite) and filters.shows("target", sprite) then
        rows.targetDebuffs[#rows.targetDebuffs + 1] = targetModel(sprite, timers, stacks)
      end
    end
    for _, sprite in ipairs(bars.debuffs.order) do
      if filters.tracked("player", sprite) and filters.shows("player", sprite) then
        rows.playerDebuffs[#rows.playerDebuffs + 1] = model(bars.debuffs.states[sprite])
      end
    end
    local armyRow = rows[ROWS[categories[tostring(ARMY)]]]
    local army = armyRow and armyModel()
    if army and filters.buffs ~= false and filters.shows("buffs", ARMY) then
      armyRow[1] = army
    end
    for _, sprite in ipairs(filters.buffs ~= false and bars.buffs.order or NO_ORDER) do
      local state = bars.buffs.states[sprite]
      local row = rows[ROWS[categories[tostring(sprite)] or state.category]]
      if row ~= nil and not (armyRow and spirits.IS_BUFF[sprite]) and filters.shows("buffs", sprite) then
        row[#row + 1] = model(state)
      end
    end
    local states = bars.buffs.states
    local missing = {}
    for key in pairs(filters.keepUp) do
      local sprite = tonumber(key)
      local wanted = categories[key] == "upkeep" and filters.shows("buffs", sprite)
      if sprite == ARMY then
        wanted = wanted and army == nil and conjures > 0
      end
      if wanted and states[sprite] == nil then
        missing[#missing + 1] = sprite
      end
    end
    table.sort(missing)
    local kept = filters.missing
    if kept ~= nil then
      local listed = {}
      for _, sprite in ipairs(missing) do
        listed[sprite] = true
      end
      for _, family in ipairs(kept.families) do
        local sprite = filters.seen[family]
        local wanted = sprite ~= nil and not listed[sprite] and filters.shows("buffs", sprite)
        if wanted and not families.up(family, states) then
          missing[#missing + 1] = sprite
          listed[sprite] = true
        end
      end
    end
    local upkeep = rows.upkeepBuffs
    for _, sprite in ipairs(missing) do
      upkeep[#upkeep + 1] = { sprite = sprite, missing = true, highlight = false }
    end
    finish(rows.targetDebuffs, filters.rank("target"))
    finish(rows.playerDebuffs, filters.rank("player"))
    finish(rows.upkeepBuffs, filters.rank("buffs"))
    finish(rows.combatBuffs, filters.rank("buffs"))
    return rows
  end

  return tracker
end

return auras
