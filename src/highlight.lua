-- The borders a highlight draws round an icon: solid, double, dashed over black, corners or none, each a fixed shape
-- that never moves, painted on one canvas. A light border is the dark band src/cooldowngroup runs a light round.
-- src/cooldowngroup marks icons with them, and the Style page lists them.
local draw = require("src/draw")
local style = require("src/style")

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

-- Clears canvas, w by h, and paints border, a src/style RUN_BORDERS id, round its edge in rgb.
function highlight.paint(canvas, w, h, rgb, border)
  canvas:Clear()
  local colour = draw.opaque(rgb)
  if border == "light" then
    frame(canvas, 0, 0, w, h, BAND, draw.opaque(style.mix(rgb, 0x000000, BAND_DARK)))
  elseif border == "solid" then
    frame(canvas, 0, 0, w, h, BAND, colour)
  elseif border == "double" then
    frame(canvas, 0, 0, w, h, BAND, colour)
    frame(canvas, BAND, BAND, w - 2 * BAND, h - 2 * BAND, 1, DARK)
    frame(canvas, BAND + 1, BAND + 1, w - 2 * BAND - 2, h - 2 * BAND - 2, 1, colour)
  elseif border == "dashed" then
    frame(canvas, 0, 0, w, h, BAND, DARK)
    dashes(canvas, "x", 0, 0, w, colour)
    dashes(canvas, "x", h - BAND, 0, w, colour)
    dashes(canvas, "y", 0, BAND, h - BAND, colour)
    dashes(canvas, "y", w - BAND, BAND, h - BAND, colour)
  elseif border == "corners" then
    local arm = math.min(ARM, w // 2, h // 2)
    for _, corner in ipairs({ { 0, 0 }, { w - arm, 0 }, { 0, h - arm }, { w - arm, h - arm } }) do
      local x, y = corner[1], corner[2]
      local edgeY = y == 0 and 0 or h - CORNER
      local edgeX = x == 0 and 0 or w - CORNER
      canvas:AddRectangle(x, edgeY, arm, CORNER, colour)
      canvas:AddRectangle(edgeX, y, CORNER, arm, colour)
    end
  end
end

-- Shows a highlight on the w by h icon at x, y on layer, just inside its 1 pixel black edge, holding its canvas and
-- what it last painted in holder under key: the canvas is built on first show, and repainted only when the size, colour
-- or border changes. Hidden with on false, or with border "none".
function highlight.show(holder, key, layer, on, x, y, w, h, rgb, border)
  local canvas = holder[key]
  if not on or border == "none" then
    if canvas ~= nil then
      draw.set(canvas, "hidden", true)
    end
    return
  end
  if canvas == nil then
    canvas = draw.new(ui.Canvas, layer)
    holder[key] = canvas
  end
  w, h = w - 2, h - 2
  draw.pos(canvas, x + 1, y + 1)
  local painted = w .. ":" .. h .. ":" .. rgb .. ":" .. border
  if holder[key .. "Painted"] ~= painted then
    holder[key .. "Painted"] = painted
    draw.size(canvas, w, h)
    highlight.paint(canvas, w, h, rgb, border)
  end
  draw.set(canvas, "hidden", false)
end

return highlight
