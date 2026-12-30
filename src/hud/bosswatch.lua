-- The boss frame of the HUD: draws on it what the game's boss bar and kill timer say, or the sample fight's, and reads
-- each again between server ticks as often as the game changes it there.
local bossbar = require("src/game/bossbar")
local bossmodel = require("src/track/bossmodel")
local bosstimer = require("src/game/bosstimer")
local samplefight = require("src/track/samplefight")

local bosswatch = {}

-- The logic ticks between two reads of a server tick, 0.2 s. The game has filled the bar's icons by the first, which
-- it does up to 4 frames after the server tick's first, and turns the timer's seconds at any time with nothing to
-- tell of it.
local STEP = 10

-- deps: { saved = src/settings/settings, on = the src/data/modules table main.lua refills, elements = the HUD's
-- elements by name, state = main.lua's { hasBoss, sample }, whose first this sets to whether the frame shows }.
function bosswatch.create(deps)
  local saved, on, state, frame = deps.saved, deps.on, deps.state, deps.elements.boss
  local bosses = bossmodel.create()
  -- What bosses last gave, and whether the game's bar showed for it without its icons read.
  local shown, unfilled = { hidden = true }, false
  -- model is that of the boss's own bar, which its tooltip reads.
  local b = { model = nil }

  -- The timer as src/game/bosstimer reads it, or nil while the frame has no use for one.
  local function timerNow()
    if not on.bossFrame or not saved.appearance().labels.bossTimer.on then
      return nil
    end
    return state.sample and samplefight.BOSS_TIMER or bosstimer.read()
  end

  local function draw()
    state.hasBoss, b.model = not shown.hidden, shown.main
    return frame.update(shown)
  end

  -- Reads the boss bar, with its icons where filled is true, and the timer, and draws both. Runs with each server
  -- tick's redraw, by when the bar's vars are in. Returns whether the frame's bounds changed.
  function b.update(filled)
    local reads = on.bossFrame and (state.sample and samplefight.BOSS or bossbar.read(filled)) or nil
    shown = bosses.update(reads, saved.appearance().bossLifepoints, timerNow())
    unfilled, frame.inUse = reads ~= nil and not filled, on.bossFrame
    return draw()
  end

  -- Draws the timer again where it changed. Returns as update does.
  local function retime()
    local was, timer = shown.timer, timerNow()
    if timer ~= nil and timer.text == was.text and timer.rgb == was.rgb then
      return false
    end
    shown.timer, shown.hidden = timer, timer == nil and shown.main == nil
    return draw()
  end

  -- Runs each logic tick with how many there were since the server tick last drawn, whose first frame may come late,
  -- and reads nothing while there is no boss and no timer. Returns as update does.
  function b.step(ticks)
    if ticks >= STEP and unfilled then
      return b.update(true)
    end
    return ticks > 0 and ticks % STEP == 0 and shown.timer ~= nil and retime()
  end

  return b
end

return bosswatch
