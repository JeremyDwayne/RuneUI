-- The borders a highlight draws round an icon: solid, double, dashed, corners or none, each a fixed shape that never
-- moves, painted on one canvas. src/cooldowngroup marks ready icons with them, and the Style page lists them.
local draw = require("src/draw")

local highlight = {}

-- A solid border's width, a double border's outer band, the dark line inside it and its inner band, a dash and the
-- gap after it, and a corner's arm and width.
local BAND = 2
local DASH = 4
local DASH_GAP = 3
local ARM = 13
local CORNER = 3
local DARK = draw.opaque(0x000000)
-- The reset lights' band width and about how long each light is.
local LIGHTS = 3
local LIGHT = 4

-- Draws a band of width t just inside the edge of the w by h box at x, y.
local function frame(canvas, x, y, w, h, t, colour)
  canvas:AddRectangle(x, y, w, t, colour)
  canvas:AddRectangle(x, y + h - t, w, t, colour)
  canvas:AddRectangle(x, y + t, t, h - 2 * t, colour)
  canvas:AddRectangle(x + w - t, y + t, t, h - 2 * t, colour)
end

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

-- Paints the span from a to b of the band t wide round the w by h edge, measured clockwise from the top left corner
-- along the top, down the right, back along the bottom and up the left, in colour.
local function along(canvas, w, h, t, a, b, colour)
  local sides = { w - t, h - t, w - t, h - t }
  local start = 0
  for side, length in ipairs(sides) do
    local from, to = math.max(a, start) - start, math.min(b, start + length) - start
    if to > from then
      local n = to - from
      if side == 1 then
        canvas:AddRectangle(from, 0, n, t, colour)
      elseif side == 2 then
        canvas:AddRectangle(w - t, from, t, n, colour)
      elseif side == 3 then
        canvas:AddRectangle(w - from - n, h - t, n, t, colour)
      else
        canvas:AddRectangle(0, h - from - n, t, n, colour)
      end
    end
    start = start + length
  end
end

-- Paints a dark band with an even number of lights in colour round the w by h edge, every other one lit: the first
-- and its alternates, or with shifted the others.
local function lights(canvas, w, h, colour, shifted)
  frame(canvas, 0, 0, w, h, LIGHTS, DARK)
  local around = 2 * (w - LIGHTS) + 2 * (h - LIGHTS)
  local count = math.max(2, around // LIGHT // 2 * 2)
  for k = shifted and 1 or 0, count - 1, 2 do
    along(canvas, w, h, LIGHTS, around * k // count, around * (k + 1) // count, colour)
  end
end

-- Clears canvas, w by h, and paints border, a src/style HIGHLIGHT_BORDERS id, round its edge in rgb. The borders
-- "lights" and "lightsShifted" are a reset's marquee lights in their two turns.
function highlight.paint(canvas, w, h, rgb, border)
  canvas:Clear()
  local colour = draw.opaque(rgb)
  if border == "solid" then
    frame(canvas, 0, 0, w, h, BAND, colour)
  elseif border == "double" then
    frame(canvas, 0, 0, w, h, BAND, colour)
    frame(canvas, BAND, BAND, w - 2 * BAND, h - 2 * BAND, 1, DARK)
    frame(canvas, BAND + 1, BAND + 1, w - 2 * BAND - 2, h - 2 * BAND - 2, 1, colour)
  elseif border == "dashed" then
    dashes(canvas, "x", 0, 0, w, colour)
    dashes(canvas, "x", h - BAND, 0, w, colour)
    dashes(canvas, "y", 0, BAND, h - BAND, colour)
    dashes(canvas, "y", w - BAND, BAND, h - BAND, colour)
  elseif border == "lights" or border == "lightsShifted" then
    lights(canvas, w, h, colour, border == "lightsShifted")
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

-- Shows a highlight round the w by h box at x, y on layer, holding its canvas and what it last painted in holder under
-- key: the canvas is built on first show, and repainted only when the size, colour or border changes. Hidden with on
-- false, or with border "none".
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
  draw.pos(canvas, x, y)
  local painted = w .. ":" .. h .. ":" .. rgb .. ":" .. border
  if holder[key .. "Painted"] ~= painted then
    holder[key .. "Painted"] = painted
    draw.size(canvas, w, h)
    highlight.paint(canvas, w, h, rgb, border)
  end
  draw.set(canvas, "hidden", false)
end

return highlight
