-- Tracks the time left and the stacks of each buff and debuff from the labels of the game's own buff bars, and builds
-- what the four rows of src/data/buffrows show. Pure: src/hud/buffhud feeds it src/game/adapter's reads of those bars
-- once per server tick.
local families = require("src/data/families")
local id = require("src/data/gameids")
local spirits = require("src/data/spirits")
local util = require("src/lib/util")

local bufftimes = {}

-- Buffs with a first time left of at most this many seconds default to the combat row.
local COMBAT_SECONDS = 60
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
local NONE = {}
-- Time is kept in tenths of a second, so a 0.6 s server tick is a whole number.
local TICK = 6
local UNITS = { m = 60, hr = 3600, d = 86400 }
-- An icon is highlighted in the last 10% of its full length, no sooner than its last 30 seconds and no later than its
-- last 3, or its last 5 for a debuff on the target, which leaves time for a queued ability and the one that renews
-- it.
local SOONEST = 30
local LATEST = 3
local TARGET_LATEST = 5
-- The tracker for the four spirits is highlighted sooner, with time left to conjure them again.
local ARMY = spirits.ARMY
local ARMY_SECONDS = 10
-- A seconds label unchanged for this many ticks after it first shows is a count, such as stacks, not a timer.
local COUNT_REPEATS = 3

-- A slot label such as "20<br>(5)", "20(5)", "6m" or "47%" as { seconds, low, text, stacks }: the most and
-- least time left the label can mean. The bars show seconds up to 60, then whole minutes, hours and days, so "6m"
-- means 360 to 419 seconds. A label with no time, such as a percent, has only its text, and an empty one reads {}.
function bufftimes.parse(label)
  if type(label) ~= "string" or label == "" then
    return {}
  end
  label = label:gsub("<br>", " ")
  local text, stacks = label:match("^(%S+) ?%((.+)%)$")
  text, stacks = text or label, stacks and stacks:gsub("[()]", "")
  local n, unit = text:match("^(%d+)(%a*)$")
  local size = unit == "" and 1 or UNITS[unit]
  if size == nil then
    return { text = text, stacks = stacks }
  end
  local seconds = tonumber(n) * size
  if size == 1 then
    return { seconds = seconds, low = seconds - 1, text = text, stacks = stacks }
  end
  return { seconds = seconds + size - 1, low = seconds, text = text, stacks = stacks }
end

-- Whether a buff or debuff with left of full to go, in tenths of a second, is highlighted, by latest seconds from its
-- end.
local function nearEnd(left, full, latest)
  return left <= math.max(latest * 10, math.min(SOONEST * 10, full / 10))
end

-- What to say of a buff or debuff kept up, from its model or nil: "missing" while it, or one of the spirits, is not
-- up, "ending" near its end, else "on".
function bufftimes.upkeep(model)
  if model == nil or model.missing then
    return "missing"
  end
  if model.highlight then
    return "ending"
  end
  return model.partial and "missing" or "on"
end

-- The model of a buff kept up while it is not running, whose tile shows icon sprite.
function bufftimes.missingTile(sprite)
  return { sprite = sprite, missing = true, highlight = false }
end

-- The row a buff first seen joins by its time left, "combat" or "upkeep", or "hidden" when it has no timer.
local function category(seconds)
  if seconds == nil then
    return "hidden"
  end
  return seconds <= COMBAT_SECONDS and "combat" or "upkeep"
end

-- The row each buff category shows in; hidden buffs show in none.
local ROWS = { combat = "combatBuffs", upkeep = "upkeepBuffs" }

-- Moves state to what label shows: a new time replaces the count, raising full when it is the longest seen,
-- and an unchanged label counts down a tick, no further than the least time the label can mean. A seconds
-- label that holds for COUNT_REPEATS ticks marks it a count for good, and fell marks a time that dropped.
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
  local parsed = bufftimes.parse(label)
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

-- Moves bar to reads and returns each buff or debuff it lacked. between and what it returns are as tracker.onTick has
-- them.
local function update(bar, reads, between)
  local appeared = {}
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
        state.category = category(state.seconds)
        appeared[#appeared + 1] = { sprite = sprite, category = state.category, slot = read.slot }
      elseif not between or read.label ~= state.label then
        follow(state, read.label)
      end
      state.icon = sprite ~= read.sprite and read.sprite or nil
      states[sprite] = state
      order[#order + 1] = sprite
    end
  end
  bar.states = states
  bar.order = order
  return appeared
end

-- { sprite, text, stacks, left, full, floor, fill, highlight } for state. left and full are seconds, full the
-- longest time left seen since it appeared, and floor the least the label can mean, which left stops at until
-- the label changes. A buff with no timer, or a count, has only sprite, text and stacks. Only a time seen falling
-- is highlighted. icon is the sprite to draw when the game shows another than the one that names the buff.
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
  local count = stacks and stacks[sprite]
  m.stacks = count and tostring(count)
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

-- Returns a tracker, which onTick feeds and rows builds the display models from.
function bufftimes.tracker()
  -- Per bar, { [sprite] = state } for each buff or debuff on it last tick, and the sprites in bar order.
  local bars = { buffs = { states = {}, order = {} }, debuffs = { states = {}, order = {} } }

  local tracker = {}

  -- Takes { buffs, debuffs }, each a list of { sprite, label, slot } in bar order, once a server tick, and returns the
  -- buffs and the debuffs it saw appear, two lists of { sprite, category, slot }. between marks reads after that
  -- tick's, for a slot the game fills late, in which an unchanged label does not count down.
  function tracker.onTick(reads, between)
    local newBuffs = update(bars.buffs, reads.buffs, between)
    return newBuffs, update(bars.debuffs, reads.debuffs, between)
  end

  -- Marks sprite, which just appeared on bar, "buffs" or "debuffs", a count for good, such as porter charges, where
  -- the game says so before its label has stood still.
  function tracker.setCount(bar, sprite)
    bars[bar].states[sprite].count = true
  end

  -- How many spirits the player can have out at once.
  local conjures = #spirits.LIST
  function tracker.setConjures(n)
    conjures = n
  end

  -- One model for the spirits up, or nil with none: the shortest time left among them, how many of the player's are
  -- up as stacks, such as "3/4", and partial while one is not.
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

  -- Whether the buff under sprite is not running, nor another of its family. The spirits' icon is while the player has
  -- one to conjure and none is up.
  function tracker.down(sprite)
    if sprite == ARMY then
      return conjures > 0 and armyModel() == nil
    end
    local family = families.of(sprite)[1]
    if family ~= nil then
      return not families.up(family, bars.buffs.states)
    end
    return bars.buffs.states[sprite] == nil
  end

  -- The model of the debuff on the game's debuff bar under sprite, as tracker.buff gives a buff's, with kind
  -- "player".
  function tracker.debuff(sprite)
    local state = bars.debuffs.states[sprite]
    local m = state and model(state)
    if m then
      m.kind = "player"
    end
    return m
  end

  -- The model of the debuff under sprite on the target, with kind "target", or nil while targetDebuffs, the debuffs
  -- on it, lacks it.
  function tracker.targetDebuff(sprite, targetDebuffs, timers, stacks)
    if util.indexOf(targetDebuffs, sprite) == nil then
      return nil
    end
    local m = targetModel(sprite, timers, stacks)
    m.kind = "target"
    return m
  end

  -- The sprites the upkeep row shows as missing: each in filters.keepUp, settings' { [tostring(sprite)] = true },
  -- that is filed there and not running, then a member seen of each family in filters.families with none running,
  -- whichever row that member runs in. filters.seen gives it by family.
  local function missingBuffs(categories, filters)
    local missing = {}
    for key in pairs(filters.keepUp) do
      local sprite = tonumber(key)
      if categories[key] == "upkeep" and filters.shows("buffs", sprite) and tracker.down(sprite) then
        missing[#missing + 1] = sprite
      end
    end
    table.sort(missing)
    for _, family in ipairs(filters.families or NONE) do
      local sprite = filters.seen[family]
      local wanted = sprite ~= nil and util.indexOf(missing, sprite) == nil and filters.shows("buffs", sprite)
      if wanted and not families.up(family, bars.buffs.states) then
        missing[#missing + 1] = sprite
      end
    end
    return missing
  end

  -- { targetDebuffs, playerDebuffs, upkeepBuffs, combatBuffs }, each up to MAX_ICONS models in filters.rank(kind)'s
  -- order, then bar order. categories is settings' row of each buff by tostring(sprite), and one it lacks goes where
  -- its first time left put it. timers and stacks give a target debuff's { left, full } in ticks and count by sprite.
  -- filters.tracked and filters.shows(kind, sprite) say whether a debuff row lists an icon and whether the weapon
  -- worn shows it, and filters.upkeep, "all", "active" or "missing", which of the upkeep row's buffs show.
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
    -- While the army icon has a row, one model for the spirits joins it in place of theirs.
    local armyRow = rows[ROWS[categories[tostring(ARMY)]]]
    local army = armyRow and armyModel()
    if army and filters.shows("buffs", ARMY) then
      armyRow[1] = army
    end
    for _, sprite in ipairs(bars.buffs.order) do
      local state = bars.buffs.states[sprite]
      local row = rows[ROWS[categories[tostring(sprite)] or state.category]]
      if row ~= nil and not (armyRow and spirits.IS_BUFF[sprite]) and filters.shows("buffs", sprite) then
        row[#row + 1] = model(state)
      end
    end
    if filters.upkeep == "missing" then
      rows.upkeepBuffs = {}
    end
    local upkeep = rows.upkeepBuffs
    for _, sprite in ipairs(filters.upkeep ~= "active" and missingBuffs(categories, filters) or NONE) do
      upkeep[#upkeep + 1] = bufftimes.missingTile(sprite)
    end
    finish(rows.targetDebuffs, filters.rank("target"))
    finish(rows.playerDebuffs, filters.rank("player"))
    finish(rows.upkeepBuffs, filters.rank("buffs"))
    finish(rows.combatBuffs, filters.rank("buffs"))
    return rows
  end

  return tracker
end

return bufftimes
