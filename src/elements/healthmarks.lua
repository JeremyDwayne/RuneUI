-- The marks on a boss's health bar where its next phases start: a notch at the bar's top and its foot, white ahead of
-- the health and grey once that has passed it, so the text between them stays clear.
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")

local healthmarks = {}

-- How wide a notch is in pixels, how tall, and the most of the bar's height it takes.
local WIDTH = 2
local HEIGHT = 8
local SHARE = 0.25
local AHEAD, PASSED = draw.opaque(draw.COLOURS.highlight), draw.opaque(0x8a8a8a)
local EDGE = draw.opaque(draw.COLOURS.border)
local NONE = {}

-- Marks on layer, over what is built on it before. setBox puts them on a bar, and update(marks, left, reversed) shows
-- marks, shares of the bar or nil for none, against the share of the boss's health left, painting only a change.
function healthmarks.create(layer)
  local canvas = draw.new(ui.Canvas, layer)
  local width, height = 0, 0
  local m = {}

  function m.setBox(x, y, w, h)
    draw.pos(canvas, x, y)
    draw.size(canvas, w, h)
    width, height = w, h
  end

  function m.update(marks, left, reversed)
    marks = marks or NONE
    -- What each mark shows, below 0 for one passed.
    local signed = {}
    for i, at in ipairs(marks) do
      signed[i] = at > (left or 0) and -at or at
    end
    if not draw.stale(canvas, width, height, reversed == true, #marks, table.unpack(signed)) then
      return
    end
    canvas:Clear()
    local pixel = draw.px(canvas, 1)
    local wide, tall = WIDTH * pixel, draw.trim(canvas, math.min(HEIGHT, height * SHARE))
    for _, at in ipairs(signed) do
      local share = math.abs(at)
      local x = draw.trim(canvas, width * (reversed and 1 - share or share)) - wide / 2
      local rgba = at < 0 and PASSED or AHEAD
      paint.rect(canvas, x - pixel, 0, wide + 2 * pixel, tall + pixel, EDGE)
      paint.rect(canvas, x, 0, wide, tall, rgba)
      paint.rect(canvas, x - pixel, height - tall - pixel, wide + 2 * pixel, tall + pixel, EDGE)
      paint.rect(canvas, x, height - tall, wide, tall, rgba)
    end
  end

  return m
end

return healthmarks
