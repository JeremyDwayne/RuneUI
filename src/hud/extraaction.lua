-- The time on the game's extra action button, the one boss fights such as Kerapac's bring up: the seconds left of the
-- buff it gave, then those until it can be used again. The buff's come from the game's buff bar. The cooldown's come
-- from how far the game's own swipe over the button is, the only thing the client draws that cooldown with.
local adapter = require("src/game/adapter")
local draw = require("src/ui/draw")
local extraactiontime = require("src/elements/extraactiontime")
local extraactions = require("src/data/extraactions")
local util = require("src/lib/util")

local extraaction = {}

-- How many server ticks the count can be off the swipe before it is taken from the swipe again, as when the game starts
-- another cooldown. A long cooldown's swipe stays on each of its pictures for over 2.
local SLACK = 4

-- over is the layer above the game's windows, on the src/data/modules table main.lua refills and buffs a
-- src/track/bufftimes tracker. Returns the functions below, with the layer the time is on and the setLook of
-- src/elements/extraactiontime.
function extraaction.create(over, on, buffs)
  local time = extraactiontime.create(over)
  -- The game draws the button at its own size, whatever the HUD's scale.
  draw.scale(time.layer, 1)
  -- The server ticks since the plugin loaded, and the one the last cooldown ends on.
  local now, finish = 0, 0
  -- The seconds left at the server tick last drawn, nil with none to show, and whether they are a buff's. Then those on
  -- the screen, whole, and whether they are.
  local left, isBuff = nil, false
  local shown, shownBuff = nil, false
  local s = { layer = time.layer, setLook = time.setLook }

  -- The seconds left of the buff the button gave, or nil with none running.
  local function buffLeft()
    for _, sprite in ipairs(extraactions.BUFFS) do
      local buff = buffs.buff(sprite)
      if buff ~= nil then
        return buff.left
      end
    end
  end

  -- The seconds left of the cooldown, or nil with none running. The swipe moves in steps, so the time is taken from it
  -- once and then counted, or the number could go back up.
  local function cooldownLeft()
    local share, picture = adapter.extraActionCooldown()
    local cooldown = picture and extraactions.COOLDOWNS[picture]
    if cooldown == nil then
      return nil
    end
    local ticks = cooldown * share
    if math.abs(finish - now - ticks) > SLACK then
      finish = now + ticks
    end
    return (finish - now) * util.TICK
  end

  -- Runs each server tick.
  function s.tick()
    now = now + 1
  end

  -- Finds what the number shows and the button it goes on with each redraw.
  function s.update()
    left = on.extraAction and buffLeft() or nil
    isBuff = left ~= nil
    if on.extraAction and not isBuff then
      left = cooldownLeft()
    end
    if left ~= nil then
      local x, y, w, h = adapter.extraActionBox()
      if x == nil then
        left = nil
      else
        time.place(x, y, w, h)
      end
    end
  end

  -- Counts down each logic tick, since seconds after the server tick last drawn.
  function s.step(since)
    local seconds = left and util.secondsLeft(left, since)
    if seconds ~= shown or isBuff ~= shownBuff then
      shown, shownBuff = seconds, isBuff
      time.show(seconds, isBuff)
    end
  end

  return s
end

return extraaction
