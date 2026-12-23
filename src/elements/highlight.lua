-- The borders a highlight draws round an icon: solid, double, dashed over black, corners or none, each a fixed shape
-- that never moves, painted on one canvas. A light border is the dark band src/elements/cooldowntile runs a light
-- round. Cooldown tiles, aura and ammo icons and timer bars' icons are marked with them, and the Style page lists
-- them.
local draw = require("src/ui/draw")
local style = require("src/settings/style")

local highlight = {}

-- A solid border's width, a double border's outer band, the dark line inside it and its inner band, a dash and the
-- gap after it, and a corner's arm and width.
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

-- Draws dashes along a side from a to b: across when along is "x" at row y, else down at column x.
local function dashes(canvas, along, fixed, a, b, colour)
  local at = a
  while at < b do
    local length = math.min(DASH, b - at)
    if along == "x" then
      canvas:AddRectangle(at, fixed, length, BAND, colour)
    else
      canvas:AddRectangle(fixed, at, BAND, length, colour)
    end
    at = at + DASH + DASH_GAP
  end
end

-- Clears canvas, side pixels square, and paints border, a src/settings/style RUN_BORDERS id, round its edge in rgb.
local function paint(canvas, side, rgb, border)
  canvas:Clear()
  local colour = draw.opaque(rgb)
  if border == "light" then
    frame(canvas, 0, 0, side, side, BAND, draw.opaque(style.mix(rgb, 0x000000, BAND_DARK)))
  elseif border == "solid" then
    frame(canvas, 0, 0, side, side, BAND, colour)
  elseif border == "double" then
    frame(canvas, 0, 0, side, side, BAND, colour)
    frame(canvas, BAND, BAND, side - 2 * BAND, side - 2 * BAND, 1, DARK)
    frame(canvas, BAND + 1, BAND + 1, side - 2 * BAND - 2, side - 2 * BAND - 2, 1, colour)
  elseif border == "dashed" then
    frame(canvas, 0, 0, side, side, BAND, DARK)
    dashes(canvas, "x", 0, 0, side, colour)
    dashes(canvas, "x", side - BAND, 0, side, colour)
    dashes(canvas, "y", 0, BAND, side - BAND, colour)
    dashes(canvas, "y", side - BAND, BAND, side - BAND, colour)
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

-- The canvas tile, { layer, x, y, size }, holds under key, just inside its 1 pixel black edge, built hidden on first
-- use. A part of the tile built after it draws over it.
function highlight.canvas(tile, key)
  if tile[key] == nil then
    tile[key] = draw.new(ui.Canvas, tile.layer)
    draw.set(tile[key], "hidden", true)
  end
  draw.pos(tile[key], tile.x + 1, tile.y + 1)
  return tile[key]
end

-- Shows a border on tile, or hides it for border "none". Its highlight.canvas under key is repainted only when the
-- size, colour or border changes.
function highlight.show(tile, key, rgb, border)
  if border == "none" then
    highlight.hide(tile, key)
    return
  end
  local canvas = highlight.canvas(tile, key)
  local side = tile.size - 2
  local painted = side .. ":" .. rgb .. ":" .. border
  if tile[key .. "Painted"] ~= painted then
    tile[key .. "Painted"] = painted
    draw.size(canvas, side, side)
    paint(canvas, side, rgb, border)
  end
  draw.set(canvas, "hidden", false)
end

-- Hides the border tile holds under key.
function highlight.hide(tile, key)
  if tile[key] ~= nil then
    draw.set(tile[key], "hidden", true)
  end
end

-- The colour and border, a src/settings/style RUN_BORDERS id, that mark an icon whose effect is kept up, by its
-- src/track/auras upkeep state: solid in rgb near its end, dashed in white while missing, none while on.
function highlight.upkeep(state, rgb)
  if state == "ending" then
    return rgb, "solid"
  end
  return draw.COLOURS.highlight, state == "missing" and "dashed" or "none"
end

return highlight
