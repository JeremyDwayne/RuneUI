-- Tracks the player's current channel, such as Asphyxiate or Rapid Fire, for the cast bar.
-- Pure: src/hud/combathud feeds it var changes and server ticks, and src/game/adapter reads the channelled ability's
-- struct.
local cooldowns = require("src/track/cooldowns")

local channel = {}

-- END_REASON while a channel runs, and once it finished on its last hit. Any other value, such as 2, cancelled it.
local RUNNING = -1
local FINISHED = 1
-- Vars a new channel sends no change for when it repeats the last channel's value.
local HELD = { "COMBATV2_CHANNEL_ABILITY_STRUCT", "COMBATV2_CHANNEL_ABILITY_ITERATIONS" }

-- Returns a tracker. readStruct returns { configName, name, icon, isCast } for a struct id, or nil. seed takes a
-- function returning a var's value at load. onVar takes every var change, onTick runs once per server tick, and
-- changed() reports once whether a channel var changed since the last call.
function channel.tracker(readStruct)
  local start = nil
  local finish = nil
  local struct = nil
  local iterations = nil
  local reason = nil
  -- Server ticks since START, and the count when the channel was cancelled. The channel's vars arrive right after
  -- the server tick of START.
  local elapsed = 0
  local cancelledAt = nil
  local changed = false
  -- The ability's info and combat style, read once per channel: the struct changes on some channels' last hit.
  local info = nil
  local infoStart = nil
  local style = nil

  local tracker = {}

  -- START and END hold the channel's first and last server tick and change together when one starts.
  function tracker.onVar(name, old, new)
    if old == new then
      return
    end
    if name == "COMBATV2_CHANNEL_START" then
      start = new
      elapsed = 0
    elseif name == "COMBATV2_CHANNEL_END" then
      finish = new
    elseif name == "COMBATV2_CHANNEL_ABILITY_STRUCT" then
      struct = new
    elseif name == "COMBATV2_CHANNEL_ABILITY_ITERATIONS" then
      iterations = new
    elseif name == "COMBATV2_CHANNEL_END_REASON" then
      reason = new
      cancelledAt = (new ~= RUNNING and new ~= FINISHED) and elapsed or nil
    else
      return
    end
    changed = true
  end

  function tracker.seed(read)
    for _, name in ipairs(HELD) do
      tracker.onVar(name, nil, read(name))
    end
  end

  function tracker.onTick()
    elapsed = elapsed + 1
  end

  function tracker.changed()
    local was = changed
    changed = false
    return was
  end

  -- Reads the running channel's info unless it has been.
  local function readInfo()
    if reason == RUNNING and struct ~= nil and start ~= nil and infoStart ~= start then
      info = readStruct(struct)
      if info ~= nil then
        infoStart = start
        style = cooldowns.styleOf((tostring(info.configName):gsub("^COMBATV2_ABILITY_", "")))
      end
    end
  end

  -- Seconds after START of each hit, one on START and then iterations more spread evenly over ticks, or nil when the
  -- iterations are unknown.
  local function hitTimes(ticks)
    if iterations == nil or iterations < 1 then
      return nil
    end
    local times = {}
    for k = 0, iterations do
      times[k + 1] = k * ticks * 6 / (iterations * 10)
    end
    return times
  end

  -- The channel as { start, name, icon, style, isCast, duration, ticksLeft, hits } while the game's own cast bar
  -- shows it, { start, cancelled = true } on the tick it is cancelled, else nil. start is its first server tick and
  -- duration the seconds the game's label first reads. The struct is read until it gives the ability's info.
  function tracker.model()
    if start == nil then
      return nil
    end
    readInfo()
    if cancelledAt ~= nil then
      return cancelledAt == elapsed and { start = start, cancelled = true } or nil
    end
    -- An END from the previous channel sits before the new START until the new END arrives.
    if (reason ~= RUNNING and reason ~= FINISHED) or finish == nil or finish <= start then
      return nil
    end
    -- The game finishes a channel on its last hit, at END, and its cast bar shows 0.6s for one more tick.
    local total = finish - start + 1
    if elapsed >= total then
      return nil
    end
    local found = infoStart == start and info or nil
    return {
      start = start,
      name = found and found.name,
      icon = found and found.icon,
      style = found and style,
      -- Whether the ability casts at its end, as Snipe does.
      isCast = found ~= nil and found.isCast == true,
      duration = total * 6 / 10,
      ticksLeft = total - elapsed,
      hits = hitTimes(finish - start),
    }
  end

  return tracker
end

return channel
