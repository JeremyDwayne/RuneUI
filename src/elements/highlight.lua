-- The borders a highlight draws round an icon: solid, double, dashed over black, corners or none, each a fixed shape
-- that never moves, painted on one canvas. A light border is the dark band src/elements/cooldowntile runs a light
-- round. Cooldown tiles, buff and ammo icons and timer bars' icons are marked with them, and Global settings lists
-- them.
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local style = require("src/settings/style")

local highlight = {}

-- A border's width in pixels where none is given, a dash and the gap after it, and a corner's arm and its width in
-- pixels.
local BAND = 2
local DASH = 4
local DASH_GAP = 3
local ARM = 13
local CORNER = 3
local DARK = draw.opaque(0x000000)
-- How much black a light border's band takes, so the light stands out on it.
local BAND_DARK = 0.55

-- Draws dashes band deep along a side from a to b: across when along is "x" at row fixed, else down at column fixed.
local function dashes(canvas, along, fixed, a, b, band, colour)
  local at = a
  while at < b do
    local length = math.min(DASH, b - at)
    if along == "x" then
      paint.rect(canvas, at, fixed, length, band, colour)
    else
      paint.rect(canvas, fixed, at, band, length, colour)
    end
    at = at + DASH + DASH_GAP
  end
end

-- Clears canvas, side square, and paints border, a src/settings/style RUN_BORDERS id, round its edge in rgb, a solid or
-- dashed one band pixels wide.
local function paintBorder(canvas, side, rgb, border, band)
  canvas:Clear()
  local colour, pixel = draw.rgba(rgb), draw.px(canvas, 1)
  if border == "light" then
    paint.frame(canvas, 0, 0, side, side, BAND, draw.rgba(style.mix(rgb, 0x000000, BAND_DARK)))
  elseif border == "solid" then
    paint.frame(canvas, 0, 0, side, side, band, colour)
  elseif border == "double" then
    paint.frame(canvas, 0, 0, side, side, BAND, colour)
    for i, line in ipairs({ DARK, colour }) do
      local inset = (BAND + i - 1) * pixel
      paint.frame(canvas, inset, inset, side - 2 * inset, side - 2 * inset, 1, line)
    end
  elseif border == "dashed" then
    paint.frame(canvas, 0, 0, side, side, band, DARK)
    local deep = band * pixel
    dashes(canvas, "x", 0, 0, side, deep, colour)
    dashes(canvas, "x", side - deep, 0, side, deep, colour)
    dashes(canvas, "y", 0, deep, side - deep, deep, colour)
    dashes(canvas, "y", side - deep, deep, side - deep, deep, colour)
  elseif border == "corners" then
    local arm, thick = math.min(ARM, draw.trim(canvas, side / 2)), CORNER * pixel
    local far, edge = side - arm, side - thick
    for _, corner in ipairs({ { 0, 0 }, { far, 0 }, { 0, far }, { far, far } }) do
      local x, y = corner[1], corner[2]
      paint.rect(canvas, x, y == 0 and 0 or edge, arm, thick, colour)
      paint.rect(canvas, x == 0 and 0 or edge, y, thick, arm, colour)
    end
  end
end

-- The canvas tile, a src/elements/icontile, holds under key, just inside its border, built hidden on first use. A part
-- of the tile built after it draws over it.
function highlight.canvas(tile, key)
  if tile[key] == nil then
    tile[key] = draw.new(ui.Canvas, tile.layer)
    tile.all[#tile.all + 1] = tile[key]
    draw.set(tile[key], "hidden", true)
  end
  draw.pos(tile[key], tile.left, tile.top)
  return tile[key]
end

-- Shows a border on tile, or hides it for border "none". A solid or dashed one is width pixels wide, or 2 for nil, up
-- to a quarter of the icon. Its highlight.canvas under key is repainted only when the size, colour, border or width
-- changes.
function highlight.show(tile, key, rgb, border, width)
  if border == "none" then
    highlight.hide(tile, key)
    return
  end
  local canvas = highlight.canvas(tile, key)
  local side = tile.side
  local band = math.min(width or BAND, draw.pixels(canvas, side) // 4)
  if draw.stale(canvas, side, rgb, border, band) then
    draw.size(canvas, side, side)
    paintBorder(canvas, side, rgb, border, band)
  end
  draw.set(canvas, "hidden", false)
end

-- Hides the border tile holds under key.
function highlight.hide(tile, key)
  if tile[key] ~= nil then
    draw.set(tile[key], "hidden", true)
  end
end

-- The colour, border and width that highlight.show marks an icon with by its src/track/bufftimes upkeep state, or nil
-- and "none" while there is nothing to mark. edge is the src/settings/alerts border it draws: solid near the effect's
-- end and dashed while it is missing. nil draws none.
function highlight.alert(state, edge)
  local border = state == "ending" and "solid" or state == "missing" and "dashed"
  if not border or edge == nil then
    return nil, "none"
  end
  return edge.colour, border, edge.width
end

return highlight
