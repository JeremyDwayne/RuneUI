-- The scale each component draws at, for src/ui/draw and src/ui/paint, which turn every place and size they are given
-- into whole pixels with it. The HUD and the options window are written for 100% and measured in units, of which one is
-- scale pixels long. A pixel is the client's own unit, which the game's Interface scaling already sizes.
--
-- Two boxes that touch in units still touch in pixels, as a far edge rounds the way the near edge after it does.
-- Borders and lines keep their width at every scale: draw.px gives it in units. A box that a canvas or an icon fills
-- goes through draw.snap or draw.trim first, so that what is worked out from it falls on whole pixels too.
local id = require("src/data/gameids")
local style = require("src/settings/style")

local scaling = {}

-- Each component's scale, none for one at 100%, and the layers and canvases, which place what they hold from their own
-- corner.
local scales = setmetatable({}, { __mode = "k" })
local holders = setmetatable({}, { __mode = "k" })
-- What a place that ends on half a pixel may be off by after the division in scaling.px.
local SLIP = 1e-6

local function round(value)
  return math.floor(value + 0.5 + SLIP)
end

-- The scale of c, 1 being 100%.
function scaling.of(c)
  return scales[c] or 1
end

function scaling.set(c, scale)
  scales[c] = scale ~= 1 and scale or nil
end

-- Has c, just built on parent, draw at parent's scale. holds says that it is a layer or a canvas.
function scaling.inherit(c, parent, holds)
  scales[c] = scales[parent]
  holders[c] = holds or nil
end

-- count pixels in c's units.
function scaling.px(c, count)
  local scale = scales[c]
  return scale == nil and count or count / scale
end

-- The whole pixels that units of c's take.
function scaling.whole(c, units)
  local scale = scales[c]
  if scale == nil then
    return units
  end
  return round(units * scale)
end

-- Where a stretch of c's units from at on, length long, starts and how long it is, in pixels. One with any length takes
-- at least a pixel.
function scaling.span(c, at, length)
  local scale = scales[c]
  if scale == nil then
    return at, length
  end
  local from = round(at * scale)
  return from, length > 0 and math.max(1, round((at + length) * scale) - from) or 0
end

-- The box at x, y in c, w by h, in units that make whole pixels.
function scaling.snap(c, x, y, w, h)
  local scale = scales[c]
  if scale == nil then
    return x, y, w, h
  end
  local left, across = scaling.span(c, x, w)
  local top, down = scaling.span(c, y, h)
  return left / scale, top / scale, across / scale, down / scale
end

-- units cut to whole pixels of c's, for the side of a square, which then stays one, and in the box it was given.
function scaling.trim(c, units)
  local scale = scales[c]
  if scale == nil then
    return math.floor(units)
  end
  return math.floor(units * scale + SLIP) / scale
end

-- The width and height in pixels of c, w by h units at x, y. What holds others clips them, and they round from its own
-- corner, so its size does too.
function scaling.size(c, x, y, w, h)
  if holders[c] then
    x, y = 0, 0
  end
  local _, across = scaling.span(c, x, w)
  local _, down = scaling.span(c, y, h)
  return across, down
end

-- The font a text of style.SIZED name's draws in at scale: the largest of its family that is no larger, so text never
-- outgrows the box it was measured for, or the client's smallest.
local function sized(name, scale)
  local font = style.SIZED[name]
  for size = math.floor(font.size * scale + SLIP), 9, -1 do
    for _, names in ipairs(font.lists) do
      -- A name the client lacks reads as nil.
      if names[size] ~= nil and id.Font[names[size]] ~= nil then
        return id.Font[names[size]]
      end
    end
  end
  return id.Font.NOTOSANS_9
end

-- The style.SIZED name of each font, and the font each draws in by scale, kept as they are looked up.
local names, fonts = nil, {}

-- The font c draws text of font in, both the client's ids, or nil for one the client lacks.
function scaling.font(c, font)
  local scale = scales[c]
  if scale == nil or font == nil then
    return font
  end
  if names == nil then
    names = {}
    for name in pairs(style.SIZED) do
      if id.Font[name] ~= nil then
        names[id.Font[name]] = name
      end
    end
  end
  local known = fonts[scale] or {}
  fonts[scale] = known
  if known[font] == nil then
    known[font] = names[font] and sized(names[font], scale) or font
  end
  return known[font]
end

return scaling
