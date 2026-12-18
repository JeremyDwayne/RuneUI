-- Tracks the player's fights for the damage meter: when one starts and ends, the damage the game's Metrics total
-- gained in it, and the abilities cast. Pure: main.lua feeds it var changes and server ticks, and src/adapter
-- reads the total and the just-used ability.
local fights = {}

-- Seconds in a server tick.
local TICK_SECONDS = 0.6
-- Server ticks out of combat that end a fight.
fights.GRACE = 10
-- The most ticks out of combat a boss bar that still names the fight's boss holds it open, enough for a phase
-- change and short of the wait for the boss to come back.
fights.BOSS_HOLD = 100
-- Ticks after an unmeasured fight ends that the total is still read for it.
fights.CATCH_UP = 100
-- The most casts a fight logs.
fights.MAX_CASTS = 600
-- Abilities the model ranks.
fights.TOP = 5

local MULTIPLIERS = { K = 1e3, M = 1e6, B = 1e9 }

-- The number in the game's damage total: "3.2K", "983K" and "1.2M" as rounded, "101,813" with precise values on.
-- nil for anything else.
function fights.parseTotal(text)
  if type(text) ~= "string" then
    return nil
  end
  local digits, suffix = text:gsub(",", ""):match("^(%d+%.?%d*)([KMB]?)$")
  local number = tonumber(digits)
  if number == nil then
    return nil
  end
  return math.floor(number * (MULTIPLIERS[suffix] or 1) + 0.5)
end

-- A number as the meter shows it: whole below a thousand, then to three figures at most with K or M.
function fights.short(number)
  if number < 1e3 then
    return string.format("%d", number)
  end
  local scaled, suffix = number / 1e3, "K"
  if number >= 1e6 then
    scaled, suffix = number / 1e6, "M"
  end
  if scaled >= 100 then
    return string.format("%d%s", math.floor(scaled + 0.5), suffix)
  end
  return string.format("%.1f%s", scaled, suffix)
end

-- Server ticks as minutes and seconds, such as "2:10".
function fights.clock(ticks)
  local seconds = math.floor(ticks * TICK_SECONDS)
  return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Damage over a fight's ticks, per second.
function fights.dps(damage, ticks)
  return math.floor(damage / (math.max(ticks, 1) * TICK_SECONDS) + 0.5)
end

local function byCasts(a, b)
  if a.casts ~= b.casts then
    return a.casts > b.casts
  end
  return a.first < b.first
end

-- Returns a tracker. onVar takes every var change and counts each send of the just-used ability as a cast, a
-- repeat of the same ability included. onTick(reads, readJustUsed) runs once per server tick with
-- { inCombat, total, shown, boss, target }: total is the Metrics total's text and shown whether its label shows,
-- since a hidden label is stale; boss is the boss bar's name and target the target's, each nil or false for
-- none. readJustUsed returns { key, name, icon } for the ability just used and is called only on a tick with a
-- cast. A fight starts on combat and ends after GRACE ticks out of it, unless the boss bar still names its boss.
-- onTick returns the fight on the tick it ends: { name, boss, ticks, damage, casts, abilities }, with boss
-- whether a boss bar showed, ticks running to its last cast or hit, damage nil when the total never showed, casts
-- a list of { ticks since the start, key } and abilities { name, icon } by key.
-- model() is nil before the first fight, then one table kept between calls: { name, active, ticks, damage, dps,
-- shown, casts, abilities }, with abilities the TOP most cast as { key, name, icon, casts }. wantsTotal() says
-- whether the total is worth reading this tick, and changed() reports once whether the model changed.
function fights.tracker()
  local now = 0
  local pending = 0
  -- The latest total read while shown.
  local total = nil
  -- The fight in progress, or the last one, which still takes damage that shows before the next starts.
  local fight = nil
  local idle = 0
  local sinceEnd = 0
  local model = nil
  local changed = false

  local tracker = {}

  function tracker.onVar(name)
    if name == "COMBATV2_JUST_USED_ABILITY" then
      pending = pending + 1
    end
  end

  local function start()
    fight = {
      start = now,
      lastActive = now,
      active = true,
      baseline = total,
      counted = 0,
      measured = false,
      bossName = nil,
      name = nil,
      casts = {},
      abilities = {},
      ranked = {},
    }
    idle = 0
    model = { abilities = {} }
    changed = true
  end

  local function damage()
    if not fight.measured then
      return nil
    end
    return fight.counted + math.max(total - fight.baseline, 0)
  end

  -- Takes a total read while shown: a drop is a reset of Metrics, which keeps what the fight had and counts on
  -- from the new total.
  local function measure(value)
    if fight.baseline == nil then
      fight.baseline = value
    elseif total ~= nil and value < total then
      fight.counted = fight.counted + math.max(total - fight.baseline, 0)
      fight.baseline = 0
    end
    if fight.active and total ~= nil and value > total then
      fight.lastActive = now
    end
    if not fight.measured or value ~= total then
      changed = true
    end
    fight.measured = true
    total = value
  end

  local function logCast(info)
    if #fight.casts >= fights.MAX_CASTS then
      return
    end
    local ability = fight.abilities[info.key]
    if ability == nil then
      ability = { key = info.key, name = info.name, icon = info.icon, casts = 0, first = #fight.ranked }
      fight.abilities[info.key] = ability
      fight.ranked[#fight.ranked + 1] = ability
    end
    ability.casts = ability.casts + 1
    fight.casts[#fight.casts + 1] = { math.max(now - 1 - fight.start, 0), info.key }
    fight.lastActive = math.max(now - 1, fight.start)
    table.sort(fight.ranked, byCasts)
    for i = 1, fights.TOP do
      local top = fight.ranked[i]
      local shown = model.abilities[i]
      if top == nil then
        model.abilities[i] = nil
      elseif shown == nil then
        model.abilities[i] = { key = top.key, name = top.name, icon = top.icon, casts = top.casts }
      else
        shown.key, shown.name, shown.icon, shown.casts = top.key, top.name, top.icon, top.casts
      end
    end
    changed = true
  end

  local function finished()
    local abilities = {}
    for key, ability in pairs(fight.abilities) do
      abilities[key] = { name = ability.name, icon = ability.icon }
    end
    return {
      name = fight.name or "",
      boss = fight.bossName ~= nil,
      ticks = fight.lastActive - fight.start + 1,
      damage = damage(),
      casts = fight.casts,
      abilities = abilities,
    }
  end

  function tracker.onTick(reads, readJustUsed)
    now = now + 1
    local casts = pending
    pending = 0
    if reads.inCombat and (fight == nil or not fight.active) then
      start()
    end
    if fight == nil then
      if reads.shown then
        total = fights.parseTotal(reads.total) or total
      end
      return nil
    end

    local value = reads.shown and fights.parseTotal(reads.total) or nil
    if value ~= nil then
      measure(value)
    end
    if not fight.active then
      sinceEnd = sinceEnd + 1
    else
      if casts > 0 then
        local info = readJustUsed()
        if info ~= nil and info.key ~= nil then
          for _ = 1, casts do
            logCast(info)
          end
        end
      end
      if reads.boss and fight.bossName == nil then
        fight.bossName = reads.boss
        changed = true
      end
      local name = fight.bossName or fight.name or reads.target or nil
      if name ~= fight.name then
        fight.name = name
        changed = true
      end
      idle = reads.inCombat and 0 or idle + 1
    end

    local ended = nil
    if fight.active and idle >= fights.GRACE then
      local held = fight.bossName ~= nil and reads.boss == fight.bossName and idle < fights.BOSS_HOLD
      if not held then
        fight.active = false
        sinceEnd = 0
        ended = finished()
        changed = true
      end
    end

    local ticks = fight.active and now - fight.start + 1 or fight.lastActive - fight.start + 1
    local shown = reads.shown == true
    if model.ticks ~= ticks or model.shown ~= shown then
      changed = true
    end
    model.name = fight.name or ""
    model.active = fight.active
    model.ticks = ticks
    model.damage = damage()
    model.dps = model.damage and fights.dps(model.damage, ticks) or nil
    model.shown = shown
    model.casts = #fight.casts
    return ended
  end

  function tracker.model()
    return model
  end

  function tracker.wantsTotal()
    if fight == nil then
      return false
    end
    return fight.active or (not fight.measured and sinceEnd < fights.CATCH_UP)
  end

  function tracker.changed()
    local was = changed
    changed = false
    return was
  end

  return tracker
end

return fights
