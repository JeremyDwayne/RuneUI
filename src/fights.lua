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
-- Ticks after a fight ends without its damage that the total is still read for it.
fights.CATCH_UP = 100
-- Ticks into a fight that a first total still comes before its first hit, so the fight counts from it.
fights.LEAD = 1
-- The most casts a fight logs.
fights.MAX_CASTS = 600

local MULTIPLIERS = { K = 1e3, M = 1e6, B = 1e9 }

-- The number in the game's damage total: "3.2K", "983K" and "1.2M" as rounded, "101,813" with precise values on.
-- nil for anything else. Also returns which of the two it reads as, "rounded" or "precise", or nil for a total
-- under a thousand, which reads the same in both.
function fights.parseTotal(text)
  if type(text) ~= "string" then
    return nil
  end
  local plain, commas = text:gsub(",", "")
  local digits, suffix = plain:match("^(%d+%.?%d*)([KMB]?)$")
  local number = tonumber(digits)
  if number == nil then
    return nil
  end
  local form = suffix ~= "" and "rounded" or commas > 0 and "precise" or nil
  return math.floor(number * (MULTIPLIERS[suffix] or 1) + 0.5), form
end

-- A whole number as the meter shows it: as it is below a thousand, then to three figures at most with K or M,
-- rounded down so it never overstates.
function fights.short(number)
  if number < 1000 then
    return string.format("%d", number)
  end
  local unit, suffix = 1000, "K"
  if number >= 1000000 then
    unit, suffix = 1000000, "M"
  end
  if number >= 100 * unit then
    return string.format("%d%s", number // unit, suffix)
  end
  local tenths = number * 10 // unit
  return string.format("%d.%d%s", tenths // 10, tenths % 10, suffix)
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

-- Damage over a fight's ticks, per minute.
function fights.dpm(damage, ticks)
  return math.floor(damage * 60 / (math.max(ticks, 1) * TICK_SECONDS) + 0.5)
end

-- The fight on boss with the most damage per second among saved src/savedfights fights, or nil.
function fights.best(list, boss)
  local best = nil
  local bestDps = nil
  for _, fight in ipairs(list) do
    if fight.boss == boss then
      local dps = fights.dps(fight.damage, fight.ticks)
      if bestDps == nil or dps > bestDps then
        best = fight
        bestDps = dps
      end
    end
  end
  return best
end

local function byNow(a, b)
  if a.now ~= b.now then
    return a.now > b.now
  end
  if a.best ~= b.best then
    return a.best > b.best
  end
  return a.key < b.key
end

-- Sets a saved fight and its cast log against another, such as the best kill of its boss: { ticks, damage,
-- casts }, each { this fight's, the other's }, and abilities, a list of { key, name, icon, now, best } with the
-- casts of each ability either fight used, this fight's most cast first.
function fights.compare(fight, log, best, bestLog)
  local byKey = {}
  local abilities = {}
  local function count(saved, casts, field)
    for _, ability in ipairs(saved.abilities) do
      if byKey[ability.key] == nil then
        local row = { key = ability.key, name = ability.name, icon = ability.icon, now = 0, best = 0 }
        byKey[ability.key] = row
        abilities[#abilities + 1] = row
      end
    end
    for _, cast in ipairs(casts) do
      local row = byKey[cast[2]]
      if row ~= nil then
        row[field] = row[field] + 1
      end
    end
  end
  count(fight, log, "now")
  count(best, bestLog, "best")
  table.sort(abilities, byNow)
  return {
    ticks = { fight.ticks, best.ticks },
    damage = { fight.damage, best.damage },
    casts = { #log, #bestLog },
    abilities = abilities,
  }
end

local function byCasts(a, b)
  if a.casts ~= b.casts then
    return a.casts > b.casts
  end
  return a.first < b.first
end

-- Returns a tracker. onVar takes every var change and counts each send of the just-used ability as a cast, a
-- repeat of the same ability included. onTick(reads, readJustUsed) runs once per server tick with
-- { inCombat, total, shown, open, boss, target }: total is the Metrics total's text, shown whether its label shows,
-- since a hidden label is stale, and open whether the Metrics window is open; boss is the boss bar's name and target
-- the target's, each nil or false for none. readJustUsed returns { key, name, icon } for the ability just used and is
-- called only on a tick with a cast. A fight starts on combat and ends after GRACE ticks out of it, unless the boss
-- bar still names its boss.
-- onTick returns the fight on the tick it ends: { name, boss, ticks, damage, casts, abilities }, with boss
-- whether a boss bar showed, ticks running to its last cast or hit, casts a list of { ticks since the start, key }
-- and abilities { name, icon } by key. damage is nil unless the total showed on that tick, so it counts every
-- hit, and unless the fight had a total to count from: the one before it, or one read within LEAD ticks.
-- model() is nil before the first fight, then one table kept between calls: { name, active, ticks, damage, dps,
-- dpm, missing, casts, abilities }, with abilities every one cast, most cast first, as { key, name, icon, casts }. Its
-- damage counts from the first total shown in the fight, and its rates run over the ticks since, so Metrics opened mid
-- fight still measures the rest. damage is nil while no total shows, and missing then says why: "closed" for Metrics
-- closed, "column" for open with no damage column, and "missed" for a fight that ended and can no longer be measured.
-- A fight that ended without its damage takes it from a total that shows before the next fight.
-- wantsTotal() says whether the total is worth reading this tick, and changed() reports once whether the model
-- changed.
function fights.tracker()
  local now = 0
  local pending = 0
  -- The latest total read while shown, and whether it counts every hit so far: not once a tick of a fight has
  -- passed without it showing.
  local total = nil
  local fresh = false
  -- Whether the total last read as "rounded" or "precise", nil until one says.
  local form = nil
  -- The fight in progress, or the last one.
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
      -- The total and tick the fight counts from, and whether that is before its first hit.
      baseline = fresh and total or nil,
      from = now,
      whole = fresh and total ~= nil,
      counted = 0,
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
    if fight.baseline == nil or not fresh then
      return nil
    end
    return fight.counted + math.max(total - fight.baseline, 0)
  end

  -- Takes a total read while shown, with how it reads. A total that changed between rounded and precise is the
  -- Metrics setting changing, not damage: the fight keeps what it had and counts on from the new reading. A drop
  -- is a reset of Metrics, which keeps what the fight had and counts on from the new total.
  local function measure(value, read)
    local reformed = read ~= nil and form ~= nil and read ~= form
    if fight.baseline == nil then
      if fight.active then
        fight.baseline = value
        fight.whole = now - fight.start <= fights.LEAD
        fight.from = fight.whole and fight.start or now
      end
    elseif reformed then
      fight.counted = fight.counted + math.max(total - fight.baseline, 0)
      fight.baseline = value
    elseif value < total then
      fight.counted = fight.counted + math.max(total - fight.baseline, 0)
      fight.baseline = 0
    end
    if fight.active and total ~= nil and value > total and not reformed then
      fight.lastActive = now
    end
    total = value
    form = read or form
    fresh = true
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
    for i, top in ipairs(fight.ranked) do
      local shown = model.abilities[i]
      if shown == nil then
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
      damage = fight.whole and damage() or nil,
      casts = fight.casts,
      abilities = abilities,
    }
  end

  -- Why the fight shows no damage.
  local function missing(reads)
    if reads.open then
      return "column"
    end
    return (fight.active or tracker.wantsTotal()) and "closed" or "missed"
  end

  function tracker.onTick(reads, readJustUsed)
    now = now + 1
    local casts = pending
    pending = 0
    if reads.inCombat and (fight == nil or not fight.active) then
      start()
    end
    local value, read = nil, nil
    if reads.shown then
      value, read = fights.parseTotal(reads.total)
    end
    if fight == nil then
      if value ~= nil then
        total = value
        form = read or form
        fresh = true
      end
      return nil
    end

    if value ~= nil then
      measure(value, read)
    elseif fight.active then
      fresh = false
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

    local last = fight.active and now or fight.lastActive
    local ticks = last - fight.start + 1
    local counted = last - fight.from + 1
    local dealt = damage()
    local why = dealt == nil and missing(reads) or nil
    if model.ticks ~= ticks or model.damage ~= dealt or model.missing ~= why then
      changed = true
    end
    model.name = fight.name or ""
    model.active = fight.active
    model.ticks = ticks
    model.damage = dealt
    model.dps = dealt and fights.dps(dealt, counted) or nil
    model.dpm = dealt and fights.dpm(dealt, counted) or nil
    model.missing = why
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
    return fight.active or (fight.baseline ~= nil and not fresh and sinceEnd < fights.CATCH_UP)
  end

  function tracker.changed()
    local was = changed
    changed = false
    return was
  end

  return tracker
end

return fights
