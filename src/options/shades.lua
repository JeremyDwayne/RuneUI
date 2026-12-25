-- The part of the colour popup that picks a colour by eye: a square of shades, white to the hue across and clear to
-- black down, a strip of hues beside it and a strip of opacity under them, each with a mark at the colour shown.
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local style = require("src/settings/style")

local shades = {}

-- The square's size, the hue strip's width and the opacity strip's height. The two are as wide as the popup's first two
-- columns of colours, which leaves the fields beside them the third.
shades.W, shades.H, shades.HUE_W, shades.OPACITY_H = 194, 100, 14, 14
local W, H, HUE_W, OPACITY_H = shades.W, shades.H, shades.HUE_W, shades.OPACITY_H
-- The hue strip's colours from top to bottom, at hues 360 down to 0.
local HUE_STOPS = { 0xFF0000FF, 0xFF00FFFF, 0x0000FFFF, 0x00FFFFFF, 0x00FF00FF, 0xFFFF00FF, 0xFF0000FF }

-- Paints canvas with the shades of hue.
local function paintSquare(canvas, hue)
  canvas:Clear()
  paint.rect(canvas, 0, 0, W, H, draw.opaque(style.rgb(hue, 1, 1)))
  paint.across(canvas, 0, 0, W, H, 0xFFFFFFFF, 0xFFFFFF00)
  paint.down(canvas, 0, 0, W, H, 0x00000000, 0x000000FF)
end

local function paintHues(canvas)
  local segment = H / (#HUE_STOPS - 1)
  for i = 1, #HUE_STOPS - 1 do
    local top = math.floor((i - 1) * segment)
    paint.down(canvas, 0, top, HUE_W, math.floor(i * segment) - top, HUE_STOPS[i], HUE_STOPS[i + 1])
  end
end

-- Paints canvas, w wide, with rgb from clear to solid.
local function paintOpacity(canvas, w, rgb)
  canvas:Clear()
  paint.checks(canvas, 0, 0, w, OPACITY_H)
  paint.across(canvas, 0, 0, w, OPACITY_H, draw.rgba(colour.with(rgb, 0)), draw.opaque(rgb))
end

-- The shades of one popup, built anew each time it opens. Returns the functions below.
function shades.create()
  -- The hue the square is in, kept across greys, which have none of their own.
  local hue = 0
  -- The boxes, canvases and marks last built, and the hue and the colour last painted on them.
  local box, square, opacity, mark, hueMark, opacityMark
  local paintedHue, paintedRgb
  local s = {}

  -- Builds the shades on parent in the square, hue and opacity boxes of layout, each { x, y, w, h }.
  function s.build(parent, layout)
    local function canvasIn(b)
      local canvas = draw.new(ui.Canvas, parent)
      draw.pos(canvas, b.x, b.y)
      draw.size(canvas, b.w, b.h)
      return canvas
    end
    local function markOf(w, h)
      return draw.rect(parent, draw.WINDOW.ring, 0, 0, w, h)
    end
    box, paintedHue, paintedRgb = layout, nil, nil
    square = canvasIn(box.square)
    paintHues(canvasIn(box.hue))
    opacity = canvasIn(box.opacity)
    mark, hueMark, opacityMark = markOf(6, 6), markOf(HUE_W + 4, 4), markOf(4, OPACITY_H + 4)
  end

  -- Marks rgb, repainting the square for a new hue and the opacity strip for a new colour. held says a press is
  -- picking, which keeps the hue it picked, as the colour's rounding to whole channels would drift it.
  function s.show(rgb, held)
    local h, sat, v = style.hsv(rgb)
    -- A hue within a degree of the one shown, 360 beside 0 among them, keeps the mark where it is.
    local apart = math.abs((h - hue + 180) % 360 - 180)
    if sat > 0 and v > 0 and not held and apart > 1 then
      hue = h
    end
    if hue ~= paintedHue then
      paintedHue = hue
      paintSquare(square, hue)
    end
    local plain = colour.plain(rgb)
    if plain ~= paintedRgb then
      paintedRgb = plain
      paintOpacity(opacity, box.opacity.w, plain)
    end
    draw.pos(mark, box.square.x + math.floor(sat * W) - 3, box.square.y + math.floor((1 - v) * H) - 3)
    draw.pos(hueMark, box.hue.x - 2, box.hue.y + math.floor((1 - hue / 360) * H) - 2)
    draw.pos(opacityMark, box.opacity.x + box.opacity.w * colour.opacity(rgb) // 100 - 2, box.opacity.y - 2)
  end

  -- The colour a press at x, y in the square, or down the hue strip with onHue, picks in place of rgb. A hue picked for
  -- a grey keeps the grey, and only the square repaints in that hue.
  function s.pick(x, y, rgb, onHue)
    local _, sat, v = style.hsv(rgb)
    local down = clamp(y / H, 0, 1)
    if onHue then
      hue = (1 - down) * 360
    else
      sat, v = clamp(x / W, 0, 1), 1 - down
    end
    return style.rgb(hue, sat, v)
  end

  -- The percent a press x across the opacity strip picks.
  function s.opacityAt(x)
    return math.floor(clamp(x / box.opacity.w, 0, 1) * 100 + 0.5)
  end

  return s
end

return shades
