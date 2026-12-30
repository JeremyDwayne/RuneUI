-- The time on the game's extra action button, the one boss fights such as Kerapac's bring up: the seconds until it can
-- be used again, drawn over it while the game shows its own swipe there.
local adapter = require("src/game/adapter")
local draw = require("src/ui/draw")
local extraactiontime = require("src/elements/extraactiontime")
local util = require("src/lib/util")

local extraaction = {}

-- The vars that hold the server ticks the cooldown started and ends on.
local START = "TOPLEVEL_V2_EXTRA_ACTION_BUTTON_COOLDOWN_START"
local FINISH = "TOPLEVEL_V2_EXTRA_ACTION_BUTTON_COOLDOWN_END"

-- over is the layer above the game's windows, and on the src/data/modules table main.lua refills. Returns the functions
-- below, with the layer the time is on and the setLook of src/elements/extraactiontime.
function extraaction.create(over, on)
  local time = extraactiontime.create(over)
  -- The game draws the button at its own size, whatever the HUD's scale.
  draw.scale(time.layer, 1)
  -- The last cooldown's vars, and the server ticks since it started.
  local start, finish, gone = 0, 0, 0
  -- The seconds left at the server tick last drawn, nil with none to show, and the whole seconds on the screen.
  local left, shown = nil, nil
  local s = { layer = time.layer, setLook = time.setLook }

  -- The vars of a cooldown change as it starts, so one running since before the plugin loaded shows no time.
  function s.onVar(name, old, new)
    if old == new then
      return
    elseif name == START then
      start, gone = new, 0
    elseif name == FINISH then
      finish = new
    end
  end

  -- Runs each server tick, before its var changes arrive.
  function s.tick()
    gone = gone + 1
  end

  -- Finds the button with each redraw, reading nothing while no cooldown runs.
  function s.update()
    local ticks = on.extraAction and start > 0 and finish - start - gone or 0
    left = nil
    if ticks > 0 then
      local x, y, w, h = adapter.extraActionBox()
      if x ~= nil then
        left = ticks * util.TICK
        time.place(x, y, w, h)
      end
    end
  end

  -- Counts down each logic tick, since seconds after the server tick last drawn.
  function s.step(since)
    local seconds = left and util.secondsLeft(left, since)
    if seconds ~= shown then
      shown = seconds
      time.show(seconds)
    end
  end

  return s
end

return extraaction
