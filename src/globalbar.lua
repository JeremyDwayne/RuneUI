-- The global cooldown strip: a dark track with a fill that runs from empty to full over the global cooldown, cut by
-- a dark notch at each of its two inner server ticks. It keeps its place between casts, so nothing moves when it
-- shows.
local draw = require("src/draw")
local hudparts = require("src/hudparts")

local globalbar = {}

local set = draw.set
local rect = draw.rect
-- The notches' colour, darker than the track so they show on it as well as on the fill.
local NOTCH = 0x0a0a0a
-- Server ticks in a global cooldown.
local TICKS = 3

-- The strip on root, drawn in look.bars.globalbar. setGlobal(since, remaining, length) shows it for a global cooldown
-- with remaining of its length seconds left at the server tick since seconds ago, or hides it when remaining is nil.
-- step(since) fills it, returning at once while it is hidden. show() and conceal(room) let it show and keep it hidden,
-- keeping its place when room is true. They and setLook(look) return whether the bounds changed.
function globalbar.create(root)
  local layer = draw.new(ui.Layer, root)
  local track = rect(layer, draw.COLOURS.border, 0, 0, 0, 0)
  local fill = rect(layer, draw.COLOURS.border, 1, 1, 0, 0)
  local parts = { track, fill }
  for _ = 1, TICKS - 1 do
    parts[#parts + 1] = rect(layer, NOTCH, 0, 0, 1, 0)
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
      local done = math.max(0, math.min(1, (length - left + since) / length))
      draw.width(fill, math.floor((own.width - 2) * done + 0.5))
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
    draw.size(track, own.width, own.height)
    draw.size(fill, 0, own.height - 2)
    set(fill, "rgb", own.rgb)
    for i = 1, TICKS - 1 do
      draw.pos(parts[2 + i], own.width * i // TICKS, 0)
      draw.size(parts[2 + i], 1, own.height)
    end
    return setBounds()
  end

  bar.setLook(hudparts.DEFAULT_LOOK)
  return bar
end

return globalbar
