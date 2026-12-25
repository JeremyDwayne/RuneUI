-- The global cooldown strip: one dark segment for each server tick of the global cooldown, with a gap between them,
-- each filling over its own tick. It keeps its place between casts, so nothing moves when it shows.
local barshell = require("src/elements/barshell")
local boxborder = require("src/elements/boxborder")
local draw = require("src/ui/draw")

local globalbar = {}

local rect = draw.rect
-- Server ticks in a global cooldown, and the space between their segments.
local TICKS = 3
local GAP = 2

-- The strip on root, a src/elements/barshell. setGlobal(since, remaining, length) shows it for a global cooldown with
-- remaining of its length seconds left at the server tick since seconds ago, or hides it when remaining is nil.
-- step(since) fills it, returning at once while it is hidden.
function globalbar.create(root)
  local layer = draw.new(ui.Layer, root)
  -- Each tick's segment, a border with the empty bar in its middle, and its fill, and the fill's widest.
  local borders, fills, inner = {}, {}, {}
  for i = 1, TICKS do
    borders[i] = boxborder.create(layer)
    fills[i] = rect(layer, draw.COLOURS.border, 0, 0, 0, 0)
    borders[i].cover()
    inner[i] = 0
  end
  -- Seconds left at the last server tick and the length of the global cooldown shown, or nil.
  local left, length = nil, 0

  local function showSegments()
    for i, border in ipairs(borders) do
      border.show(left ~= nil)
      draw.set(fills[i], "hidden", left == nil)
    end
  end

  local bar = barshell.create(layer, "globalbar", function(own, _, width)
    draw.size(layer, width, own.height)
    local w = width - GAP * (TICKS - 1)
    for i = 1, TICKS do
      local x = (i - 1) * w // TICKS + (i - 1) * GAP
      local segment = i * w // TICKS + (i - 1) * GAP - x
      local edge = borders[i].place(x, 0, segment, own.height, own.border)
      inner[i] = math.max(0, segment - 2 * edge)
      draw.pos(fills[i], x + edge, edge)
      draw.size(fills[i], 0, own.height - 2 * edge)
      draw.set(fills[i], "rgb", own.rgb)
    end
    showSegments()
  end)

  function bar.step(since)
    if left ~= nil and not bar.hidden then
      local done = clamp((length - left + since) / length, 0, 1) * TICKS
      for i, fill in ipairs(fills) do
        local w = draw.trim(fill, inner[i] * clamp(done - i + 1, 0, 1) + draw.px(fill, 0.5))
        draw.width(fill, math.min(w, inner[i]))
      end
    end
  end

  function bar.setGlobal(since, remaining, total)
    left, length = remaining, total or 0
    showSegments()
    bar.step(since)
  end

  function bar.show()
    return bar.reveal()
  end

  bar.show()
  return bar
end

return globalbar
