-- The border round a player or target frame, a bar, a party cell or the damage meter, inside its edge: a
-- src/settings/tileborder, square, or rounded with a dark line outside its own and the corners cut.
-- src/elements/icontile paints those of icons with it.
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local boxborder = {}

local SHADE = draw.opaque(draw.COLOURS.border)
-- The least width and height a rounded border fits round, leaving a bar's fill half its height. A smaller box has a
-- square one.
boxborder.MIN = 8

-- The widest border that shows whole in a box whose shorter side is side pixels.
function boxborder.widest(side, rounded)
  return util.whole(clamp(side // 4 - (rounded and 1 or 0), 1, tileborder.WIDTH.max))
end

-- border as a w by h box has it, square where a rounded one does not fit, and how far in from the box's edge what it
-- holds goes: as wide as the border draws, or a pixel with none.
function boxborder.fit(border, w, h)
  local side = math.min(w, h)
  if border.rounded and side < boxborder.MIN then
    border = tileborder.shaped(border, false)
  end
  return border, math.max(1, tileborder.drawn(border, side))
end

-- Paints border on canvas just inside the w by h box at x, y, edge pixels wide with a rounded one's dark line, and
-- nothing for one with no width.
function boxborder.paint(canvas, x, y, w, h, border, edge)
  local rgba = draw.rgba(border.colour)
  if border.width == 0 then
    return
  elseif not border.rounded then
    highlight.frame(canvas, x, y, w, h, edge, rgba)
    return
  end
  for at, line in ipairs({ SHADE, rgba }) do
    local inset, corner = at - 1, at == 1 and 2 or 1
    local from, far = at + 1, corner + at - 1
    canvas:AddRectangle(x + from, y + inset, w - 2 * from, 1, line)
    canvas:AddRectangle(x + from, y + h - 1 - inset, w - 2 * from, 1, line)
    canvas:AddRectangle(x + inset, y + from, 1, h - 2 * from, line)
    canvas:AddRectangle(x + w - 1 - inset, y + from, 1, h - 2 * from, line)
    for _, left in ipairs({ x + at, x + w - 1 - far }) do
      for _, top in ipairs({ y + at, y + h - 1 - far }) do
        canvas:AddRectangle(left, top, corner, corner, line)
      end
    end
  end
  if edge > 2 then
    highlight.frame(canvas, x + 2, y + 2, w - 4, h - 4, edge - 2, rgba)
  end
end

-- A border on layer for what is built on it next: { parts, cover(), place(x, y, w, h, border), show(on) }.
-- - cover builds the part that draws the border over what the box holds, so call it after that and before the labels.
-- - place puts border round the w by h box at x, y and returns how far in from the box's edge what it holds goes.
-- - show shows the border or hides it, shown until told. parts lists what is built, for a caller that fades them.
function boxborder.create(layer)
  -- The black behind a see-through bar and under its border's colour, which one with no border goes without.
  local back = draw.rect(layer, draw.COLOURS.border, 0, 0, 0, 0)
  local box = { parts = { back } }
  local over
  local shown, bordered = true, false

  function box.cover()
    over = draw.new(ui.Canvas, layer)
    box.parts[2] = over
  end

  function box.show(on)
    shown = on
    draw.hideAll(box.parts, not (shown and bordered))
  end

  function box.place(x, y, w, h, border)
    local fitted, edge = boxborder.fit(border, w, h)
    bordered = fitted.width > 0
    -- Black goes under the line too, but for a see-through one, which would show it in two tones.
    local inset = colour.opacity(border.colour) < 100 and edge or 1
    draw.pos(back, x + inset, y + inset)
    draw.size(back, w - 2 * inset, h - 2 * inset)
    draw.pos(over, x, y)
    draw.size(over, w, h)
    if draw.stale(over, w, h, fitted) then
      over:Clear()
      boxborder.paint(over, 0, 0, w, h, fitted, edge)
    end
    box.show(shown)
    return edge
  end

  return box
end

return boxborder
