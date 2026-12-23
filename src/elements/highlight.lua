-- The borders a highlight draws round an icon: solid, double, dashed over black, corners or none, each a fixed shape
-- that never moves, painted on one canvas. A light border is the dark band src/elements/cooldowntile runs a light
-- round. Cooldown tiles, aura and ammo icons and timer bars' icons are marked with them, and the Style page lists
-- them.
local draw = require("src/ui/draw")
local style = require("src/settings/style")

local highlight = {}

-- A border's width where none is given, a dash and the gap after it, and a corner's arm and width.
local BAND = 2
local DASH = 4
local DASH_GAP = 3
local ARM = 13
local CORNER = 3
local DARK = draw.opaque(0x000000)
-- How much black a light border's band takes, so the light stands out on it.
local BAND_DARK = 0.55

-- Draws a band of width t just inside the edge of the w by h box at x, y.
local function frame(canvas, x, y, w, h, t, colour)
  canvas:AddRectangle(x, y, w, t, colour)
  canvas:AddRectangle(x, y + h - t, w, t, colour)
  canvas:AddRectangle(x, y + t, t, h - 2 * t, colour)
  canvas:AddRectangle(x + w - t, y + t, t, h - 2 * t, colour)
end
highlight.frame = frame

-- Draws dashes band wide along a side from a to b: across when along is "x" at row fixed, else down at column fixed.
local function dashes(canvas, along, fixed, a, b, band, colour)
  local at = a
  while at < b do
    local length = math.min(DASH, b - at)
    if along == "x" then
      canvas:AddRectangle(at, fixed, length, band, colour)
    else
      canvas:AddRectangle(fixed, at, band, length, colour)
    end
    at = at + DASH + DASH_GAP
  end
end

-- Clears canvas, side pixels square, and paints border, a src/settings/style RUN_BORDERS id, round its edge in rgb, a
-- solid or dashed one band wide.
local function paint(canvas, side, rgb, border, band)
  canvas:Clear()
  local colour = draw.rgba(rgb)
  if border == "light" then
    frame(canvas, 0, 0, side, side, BAND, draw.rgba(style.mix(rgb, 0x000000, BAND_DARK)))
  elseif border == "solid" then
    frame(canvas, 0, 0, side, side, band, colour)
  elseif border == "double" then
    frame(canvas, 0, 0, side, side, BAND, colour)
    frame(canvas, BAND, BAND, side - 2 * BAND, side - 2 * BAND, 1, DARK)
    frame(canvas, BAND + 1, BAND + 1, side - 2 * BAND - 2, side - 2 * BAND - 2, 1, colour)
  elseif border == "dashed" then
    frame(canvas, 0, 0, side, side, band, DARK)
    dashes(canvas, "x", 0, 0, side, band, colour)
    dashes(canvas, "x", side - band, 0, side, band, colour)
    dashes(canvas, "y", 0, band, side - band, band, colour)
    dashes(canvas, "y", side - band, band, side - band, band, colour)
  elseif border == "corners" then
    local arm = math.min(ARM, side // 2)
    local far, edge = side - arm, side - CORNER
    for _, corner in ipairs({ { 0, 0 }, { far, 0 }, { 0, far }, { far, far } }) do
      local x, y = corner[1], corner[2]
      canvas:AddRectangle(x, y == 0 and 0 or edge, arm, CORNER, colour)
      canvas:AddRectangle(x == 0 and 0 or edge, y, CORNER, arm, colour)
    end
  end
end

-- The canvas tile, a src/elements/icontile, holds under key, just inside its border, built hidden on first use. A part
-- of the tile built after it draws over it.
function highlight.canvas(tile, key)
  if tile[key] == nil then
    tile[key] = draw.new(ui.Canvas, tile.layer)
    draw.set(tile[key], "hidden", true)
  end
  draw.pos(tile[key], tile.left, tile.top)
  return tile[key]
end

-- Shows a border on tile, or hides it for border "none". A solid or dashed one is width wide, or its usual width for
-- nil, up to a quarter of the icon. Its highlight.canvas under key is repainted only when the size, colour, border or
-- width changes.
function highlight.show(tile, key, rgb, border, width)
  if border == "none" then
    highlight.hide(tile, key)
    return
  end
  local canvas = highlight.canvas(tile, key)
  local side = tile.side
  local band = math.min(width or BAND, side // 4)
  local painted = side .. ":" .. rgb .. ":" .. border .. band
  if tile[key .. "Painted"] ~= painted then
    tile[key .. "Painted"] = painted
    draw.size(canvas, side, side)
    paint(canvas, side, rgb, border, band)
  end
  draw.set(canvas, "hidden", false)
end

-- Hides the border tile holds under key.
function highlight.hide(tile, key)
  if tile[key] ~= nil then
    draw.set(tile[key], "hidden", true)
  end
end

-- The colour, border and width that highlight.show marks an icon with by its src/track/auras upkeep state, or nil and
-- "none" while there is nothing to mark. edge is the src/settings/alerts border it draws: solid near the effect's end
-- and dashed while it is missing. nil draws none.
function highlight.alert(state, edge)
  local border = state == "ending" and "solid" or state == "missing" and "dashed"
  if not border or edge == nil then
    return nil, "none"
  end
  return edge.colour, border, edge.width
end

return highlight
