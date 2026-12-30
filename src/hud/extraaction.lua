-- The time on the game's extra action button, the one boss fights such as Kerapac's bring up: the seconds until it can
-- be used again, drawn over it while the game shows its own swipe there. The time comes from how far that swipe is, the
-- only thing the client draws this cooldown with.
local adapter = require("src/game/adapter")
local draw = require("src/ui/draw")
local extraactiontime = require("src/elements/extraactiontime")
local util = require("src/lib/util")

local extraaction = {}

-- How many server ticks the count can be off the swipe before it is taken from the swipe again, as when the game starts
-- another cooldown. A long cooldown's swipe stays on each of its pictures for over 2.
local SLACK = 4

-- over is the layer above the game's windows, and on the src/data/modules table main.lua refills. Returns the functions
-- below, with the layer the time is on and the setLook of src/elements/extraactiontime.
function extraaction.create(over, on)
  local time = extraactiontime.create(over)
  -- The game draws the button at its own size, whatever the HUD's scale.
  draw.scale(time.layer, 1)
  -- The server ticks since the plugin loaded, and the one the last cooldown ends on.
  local now, finish = 0, 0
  -- The seconds left at the server tick last drawn, nil with none to show, and the whole seconds on the screen.
  local left, shown = nil, nil
  local s = { layer = time.layer, setLook = time.setLook }

  -- Runs each server tick.
  function s.tick()
    now = now + 1
  end

  -- Finds the button and its swipe with each redraw. The swipe moves in steps, so the time is taken from it once and
  -- then counted, or the number could go back up.
  function s.update()
    left = nil
    if not on.extraAction then
      return
    end
    local ticks, x, y, w, h = adapter.extraActionCooldown()
    if x ~= nil then
      if math.abs(finish - now - ticks) > SLACK then
        finish = now + ticks
      end
      left = (finish - now) * util.TICK
      time.place(x, y, w, h)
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
