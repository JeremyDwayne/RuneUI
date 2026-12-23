-- The border round a player or target frame, a bar or a party cell: a black line, or a rounded one, a light line in a
-- dark one with its corners cut. src/elements/icontile paints the rounded one round icons too.
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local tileborder = require("src/settings/tileborder")

local boxborder = {}

local set = draw.set
local SHADE = draw.opaque(draw.COLOURS.border)
local LINE = draw.opaque(tileborder.HUD.rounded.colour)
-- The least width and height a rounded border fits round, leaving a bar's fill half its height. A smaller box has the
-- black line.
boxborder.MIN = 8

-- Whether a box w by h in a border of shape, "rounded" or "square", has a rounded one.
function boxborder.rounds(w, h, shape)
  return shape == "rounded" and w >= boxborder.MIN and h >= boxborder.MIN
end

-- Paints a rounded border on canvas just inside the w by h box at x, y: a dark line, and inside it a light one thick
-- pixels wide, 1 when nil, of the canvas colour rgba, the HUD's when nil.
function boxborder.paint(canvas, x, y, w, h, rgba, thick)
  for at, colour in ipairs({ SHADE, rgba or LINE }) do
    local inset, corner = at - 1, at == 1 and 2 or 1
    local from, far = at + 1, corner + at - 1
    canvas:AddRectangle(x + from, y + inset, w - 2 * from, 1, colour)
    canvas:AddRectangle(x + from, y + h - 1 - inset, w - 2 * from, 1, colour)
    canvas:AddRectangle(x + inset, y + from, 1, h - 2 * from, colour)
    canvas:AddRectangle(x + w - 1 - inset, y + from, 1, h - 2 * from, colour)
    for _, left in ipairs({ x + at, x + w - 1 - far }) do
      for _, top in ipairs({ y + at, y + h - 1 - far }) do
        canvas:AddRectangle(left, top, corner, corner, colour)
      end
    end
  end
  if thick ~= nil and thick > 1 then
    highlight.frame(canvas, x + 2, y + 2, w - 4, h - 4, thick - 1, rgba)
  end
end

-- A border on layer for what is built on it next: { parts, cover(), place(x, y, w, h, shape), show(on) }.
-- - cover builds the part that draws over what the box holds, so call it before the labels.
-- - place puts the border round the w by h box at x, y, rounded where rounds says so, and returns how far in from the
--   box's edge what it holds goes.
-- - show shows the border or hides it, shown until told. parts lists what is built, for a caller that fades them.
function boxborder.create(layer)
  local back = draw.rect(layer, draw.COLOURS.border, 0, 0, 0, 0)
  local border = { parts = { back } }
  local over = nil
  local shown, rounded = true, false
  -- The size the rounded border was painted at.
  local paintedW, paintedH = nil, nil

  function border.cover()
    over = draw.new(ui.Canvas, layer)
    border.parts[2] = over
  end

  function border.show(on)
    shown = on
    set(back, "hidden", not on)
    if over ~= nil then
      set(over, "hidden", not (on and rounded))
    end
  end

  function border.place(x, y, w, h, shape)
    rounded = boxborder.rounds(w, h, shape)
    -- The black behind a see-through bar stays inside the cut corners.
    local inset = rounded and 1 or 0
    draw.pos(back, x + inset, y + inset)
    draw.size(back, w - 2 * inset, h - 2 * inset)
    if rounded then
      if over == nil then
        border.cover()
      end
      draw.pos(over, x, y)
      draw.size(over, w, h)
      if w ~= paintedW or h ~= paintedH then
        paintedW, paintedH = w, h
        over:Clear()
        boxborder.paint(over, 0, 0, w, h)
      end
    end
    border.show(shown)
    return inset + 1
  end

  return border
end

return boxborder
