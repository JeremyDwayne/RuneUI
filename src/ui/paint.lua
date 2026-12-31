-- What RuneUI draws on a ui.Canvas: rectangles, lines, gradients and text, and the shapes made of them, such as a
-- padlock. Places and sizes are in the canvas's units and the thickness of an edge in pixels, as src/ui/scaling has
-- them. Colours are 0xRRGGBBAA, as draw.opaque and draw.rgba give them, but where a shape takes an rgb.
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local scaling = require("src/ui/scaling")

local paint = {}

-- The box in canvas's pixels.
local function pixels(canvas, x, y, w, h)
  local left, across = scaling.span(canvas, x, w)
  local top, down = scaling.span(canvas, y, h)
  return left, top, across, down
end

function paint.rect(canvas, x, y, w, h, rgba)
  x, y, w, h = pixels(canvas, x, y, w, h)
  canvas:AddRectangle(x, y, w, h, rgba)
end
local rect = paint.rect

-- A box of face inside an edge as wide as thickness, 1 when nil.
function paint.box(canvas, x, y, w, h, edge, face, thickness)
  local t = draw.px(canvas, thickness or 1)
  rect(canvas, x, y, w, h, edge)
  rect(canvas, x + t, y + t, w - 2 * t, h - 2 * t, face)
end

-- A band as wide as thickness just inside the edge of a box, with nothing in its middle.
function paint.frame(canvas, x, y, w, h, thickness, rgba)
  local t = draw.px(canvas, thickness)
  rect(canvas, x, y, w, t, rgba)
  rect(canvas, x, y + h - t, w, t, rgba)
  rect(canvas, x, y + t, t, h - 2 * t, rgba)
  rect(canvas, x + w - t, y + t, t, h - 2 * t, rgba)
end

-- A line, thickness units wide, or nothing where the client refuses it.
function paint.line(canvas, fromX, fromY, toX, toY, thickness, rgba)
  fromX, fromY = scaling.whole(canvas, fromX), scaling.whole(canvas, fromY)
  toX, toY = scaling.whole(canvas, toX), scaling.whole(canvas, toY)
  thickness = math.max(1, scaling.whole(canvas, thickness))
  pcall(canvas.AddLine, canvas, fromX, fromY, toX, toY, thickness, rgba)
end

-- A ring in rgb as wide as thickness just inside a side by side box, each pixel as opaque as the ring covers of it,
-- which keeps its edges smooth. Lines cannot draw one, as they leave gaps where they meet at an angle.
function paint.ring(canvas, side, thickness, rgb)
  local unit = draw.px(canvas, 1)
  side, thickness = scaling.whole(canvas, side), scaling.whole(canvas, thickness)
  local middle = (side - 1) / 2
  -- How much of the pixel at column and row the ring covers, in percent.
  local function covered(column, row)
    local out = math.sqrt((column - middle) ^ 2 + (row - middle) ^ 2)
    local off = math.abs(out - (side - thickness) / 2)
    return math.floor(clamp((thickness + 1) / 2 - off, 0, 1) * 100 + 0.5)
  end
  for row = 0, side - 1 do
    local from = 0
    for column = 1, side do
      local percent = covered(from, row)
      if column == side or covered(column, row) ~= percent then
        if percent > 0 then
          rect(canvas, from * unit, row * unit, (column - from) * unit, unit, draw.rgba(colour.with(rgb, percent)))
        end
        from = column
      end
    end
  end
end

-- A box running from one colour at its left, or its top, to another.
function paint.across(canvas, x, y, w, h, from, to)
  x, y, w, h = pixels(canvas, x, y, w, h)
  canvas:AddGradientH(x, y, w, h, from, to)
end
function paint.down(canvas, x, y, w, h, from, to)
  x, y, w, h = pixels(canvas, x, y, w, h)
  canvas:AddGradientV(x, y, w, h, from, to)
end

-- Fills a w by h canvas with repeats of art, a src/data/textures one, tinted so that its average has rgb's hue, at
-- strength percent. The last of them go past the canvas, for the layer it is on to clip. Draws nothing where the client
-- lacks the picture or refuses it.
function paint.texture(canvas, w, h, art, rgb, strength)
  canvas:Clear()
  if art.sprite == nil then
    return
  end
  local opacity = math.floor(colour.opacity(rgb) * strength / 100 + 0.5)
  local rgba, side = draw.rgba(colour.with(colour.hueTint(rgb, art.rgb), opacity)), art.size
  for row = 0, math.ceil(h / side) - 1 do
    for column = 0, math.ceil(w / side) - 1 do
      local x, y, across, down = pixels(canvas, column * side, row * side, side, side)
      pcall(canvas.AddSprite, canvas, x, y, across, down, art.sprite, rgba)
    end
  end
end

-- Text by config, a draw.textConfig.
function paint.text(canvas, x, y, w, h, text, config)
  x, y, w, h = pixels(canvas, x, y, w, h)
  canvas:AddText(x, y, w, h, text, draw.configOn(canvas, config))
end

-- The configs of paint.edgedText by font and colour, each built once.
local edgedConfigs = {}

local function edgedConfig(font, rgb)
  local key = tostring(font) .. ":" .. draw.rgba(rgb)
  if edgedConfigs[key] == nil then
    edgedConfigs[key] = draw.textConfig(font, ui.AlignMode.CENTRE, rgb, true)
  end
  return edgedConfigs[key]
end

-- Text centred in a box, in font and rgb over four copies in edgeRgb a pixel off diagonally, the outline
-- draw.edgedText draws with five components.
function paint.edgedText(canvas, x, y, w, h, text, font, rgb, edgeRgb)
  local edge = edgedConfig(font, edgeRgb)
  for dy = -1, 1, 2 do
    for dx = -1, 1, 2 do
      paint.text(canvas, x + draw.px(canvas, dx), y + draw.px(canvas, dy), w, h, text, edge)
    end
  end
  paint.text(canvas, x, y, w, h, text, edgedConfig(font, rgb))
end

-- A tick 12 by 10 in rgb.
function paint.tick(canvas, rgb)
  paint.line(canvas, 1, 5, 4, 8, 2, draw.opaque(rgb))
  paint.line(canvas, 4, 8, 10, 1, 2, draw.opaque(rgb))
end

-- Has canvas be a white padlock with a black edge, or while open a gold one with its shackle swung out to the left, for
-- the bottom right corner of an icon size units wide. Returns how far right and down of the icon's corner it goes.
function paint.padlock(canvas, size, open)
  -- Its parts are worked out in pixels, so that both its sides match at every scale. unit is one of those.
  local unit = draw.px(canvas, 1)
  size = scaling.whole(canvas, size)
  local w = (size + 2) // 6 * 2 + 1
  local inner = w - 2
  local thick, inset, bar, body = 2, inner // 5, inner * 4 // 9, inner * 6 // 9
  local h = bar + body + 2
  -- How far left of the body an open one's shackle goes, which leaves its right side in the body's left hole.
  local swing = open and inner // 2 + 1 or 0
  canvas:Clear()
  draw.size(canvas, (w + swing) * unit, h * unit)
  -- The shackle's top and sides, then the body, each as { x, y, w, h } inside the edge.
  local parts = {
    { inset, 0, inner - 2 * inset, thick },
    { inset, 0, thick, bar },
    { inner - inset - thick, 0, thick, bar },
    { swing, bar, inner, body },
  }
  local black, rgba = draw.opaque(draw.COLOURS.border), draw.opaque(open and draw.COLOURS.gold or draw.COLOURS.text)
  local function add(px, py, pw, ph, fill)
    rect(canvas, px * unit, py * unit, pw * unit, ph * unit, fill)
  end
  for _, part in ipairs(parts) do
    add(part[1], part[2], part[3] + 2, part[4] + 2, black)
  end
  for _, part in ipairs(parts) do
    add(part[1] + 1, part[2] + 1, part[3], part[4], rgba)
  end
  local keyW, keyH = inner // 12 * 2 + 1, body // 2
  add(1 + swing + (inner - keyW) // 2, 1 + bar + (body - keyH) // 2, keyW, keyH, black)
  return (size - w - swing - 1) * unit, (size - h - 1) * unit
end

local DASH = 6
local DASH_GAP = 4

-- The outline of a box in dashes as wide as thickness, inside its edges.
function paint.dashedBox(canvas, x0, y0, w, h, thickness, rgba)
  local t = draw.px(canvas, thickness)
  for x = 0, w - 1, DASH + DASH_GAP do
    local length = math.min(DASH, w - x)
    rect(canvas, x0 + x, y0, length, t, rgba)
    rect(canvas, x0 + x, y0 + h - t, length, t, rgba)
  end
  for y = 0, h - 1, DASH + DASH_GAP do
    local length = math.min(DASH, h - y)
    rect(canvas, x0, y0 + y, t, length, rgba)
    rect(canvas, x0 + w - t, y0 + y, t, length, rgba)
  end
end

-- The side of a paint.checks square, and the two greys.
local CHECK = 5
local CHECKS = { draw.opaque(0x5a5a5a), draw.opaque(0xb4b4b4) }

-- Grey squares, for a see-through colour to show over.
function paint.checks(canvas, x, y, w, h)
  rect(canvas, x, y, w, h, CHECKS[1])
  for row = 0, (h - 1) // CHECK do
    for column = row % 2, (w - 1) // CHECK, 2 do
      local dx, dy = column * CHECK, row * CHECK
      rect(canvas, x + dx, y + dy, math.min(CHECK, w - dx), math.min(CHECK, h - dy), CHECKS[2])
    end
  end
end

-- A box of rgb as a page shows a colour, over paint.checks while it is see-through.
function paint.swatch(canvas, x, y, w, h, rgb)
  if colour.opacity(rgb) < 100 then
    paint.checks(canvas, x, y, w, h)
  end
  rect(canvas, x, y, w, h, draw.rgba(rgb))
end

-- A strip that runs from no health at its left to full at its right in stops, as src/settings/style healthLook gives
-- them.
function paint.blend(canvas, x, y, w, h, stops)
  local right, rgb = w, stops[1].rgb
  for _, stop in ipairs(stops) do
    local left = w * stop.at // 100
    if left < right then
      paint.across(canvas, x + left, y, right - left, h, draw.rgba(stop.rgb), draw.rgba(rgb))
    end
    right, rgb = left, stop.rgb
  end
  if right > 0 then
    rect(canvas, x, y, right, h, draw.rgba(rgb))
  end
end

return paint
