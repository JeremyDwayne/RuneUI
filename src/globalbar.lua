-- The global cooldown strip: one dark segment for each server tick of the global cooldown, with a gap between them,
-- each filling over its own tick. It keeps its place between casts, so nothing moves when it shows.
local draw = require("src/draw")
local hudparts = require("src/hudparts")

local globalbar = {}

local set = draw.set
local rect = draw.rect
-- Server ticks in a global cooldown, and the pixels between their segments.
local TICKS = 3
local GAP = 2

-- The strip on root, drawn in look.bars.globalbar. setGlobal(since, remaining, length) shows it for a global cooldown
-- with remaining of its length seconds left at the server tick since seconds ago, or hides it when remaining is nil.
-- step(since) fills it, returning at once while it is hidden. show() and conceal(room) let it show and keep it hidden,
-- keeping its place when room is true. They and setLook(look) return whether the bounds changed.
function globalbar.create(root)
  local layer = draw.new(ui.Layer, root)
  -- Each tick's segment and its fill, and the fill's widest.
  local tracks, fills, inner, parts = {}, {}, {}, {}
  for i = 1, TICKS do
    tracks[i] = rect(layer, draw.COLOURS.border, 0, 0, 0, 0)
    fills[i] = rect(layer, draw.COLOURS.border, 0, 1, 0, 0)
    inner[i] = 0
    parts[#parts + 1] = tracks[i]
    parts[#parts + 1] = fills[i]
  end
  draw.hideAll(parts, true)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local bar = { layer = layer, bounds = bounds }
  local shown, own = nil, nil
  local hidden, room = false, true
  -- Seconds left at the last server tick and the length of the global cooldown shown, or nil.
  local left, length = nil, 0

  local function setBounds()
    local w, h = own.width, own.height
    if hidden and not room then
      w, h = 0, 0
    end
    local moved = bounds.w ~= w or bounds.h ~= h
    bounds.w, bounds.h = w, h
    return moved
  end

  function bar.step(since)
    if left ~= nil and not hidden then
      local done = math.max(0, math.min(1, (length - left + since) / length)) * TICKS
      for i = 1, TICKS do
        draw.width(fills[i], math.floor(inner[i] * math.max(0, math.min(1, done - i + 1)) + 0.5))
      end
    end
  end

  function bar.setGlobal(since, remaining, total)
    left, length = remaining, total or 0
    draw.hideAll(parts, remaining == nil)
    bar.step(since)
  end

  function bar.show()
    hidden = false
    set(layer, "hidden", false)
    return setBounds()
  end

  function bar.conceal(keep)
    hidden, room = true, keep
    set(layer, "hidden", true)
    return setBounds()
  end

  function bar.setLook(look)
    if look == shown then
      return false
    end
    shown, own = look, look.bars.globalbar
    draw.size(layer, own.width, own.height)
    local w = own.width - GAP * (TICKS - 1)
    for i = 1, TICKS do
      local x = (i - 1) * w // TICKS + (i - 1) * GAP
      local segment = i * w // TICKS + (i - 1) * GAP - x
      inner[i] = math.max(0, segment - 2)
      draw.pos(tracks[i], x, 0)
      draw.size(tracks[i], segment, own.height)
      draw.pos(fills[i], x + 1, 1)
      draw.size(fills[i], 0, own.height - 2)
      set(fills[i], "rgb", own.rgb)
    end
    return setBounds()
  end

  bar.setLook(hudparts.DEFAULT_LOOK)
  return bar
end

return globalbar
