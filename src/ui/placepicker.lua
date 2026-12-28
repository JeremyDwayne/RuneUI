-- A picker of where a text or a set of tags sits: a square for each place, on and round a stone face that stands for
-- the icon, bar or frame it goes with.
local draw = require("src/ui/draw")
local paint = require("src/ui/paint")
local tagplaces = require("src/lib/tagplaces")

local placepicker = {}

local W = draw.WINDOW
local STONE = 0x8f8674
local GAP = 2

-- The nine places of a text on what it goes with, from the top left, or with outside the eight round it.
local function nine(outside)
  local spots = {}
  for place = 1, 9 do
    if place ~= 5 or not outside then
      spots[#spots + 1] = { id = place, col = (place - 1) % 3, row = (place - 1) // 3 }
    end
  end
  return spots
end

-- The 21 places of a member's tags: nine on the frame and three along each of its sides.
local function tags()
  local spots = {}
  for i, place in ipairs(tagplaces.PLACES) do
    local col, row = place.col + 1, place.row + 1
    if place.side == "left" or place.side == "right" then
      col = place.side == "left" and 0 or 4
    elseif place.side ~= nil then
      row = place.side == "top" and 0 or 4
    end
    spots[i] = { id = place.id, col = col, row = row }
  end
  return spots
end

-- Each picker's places, how many squares go across and down it, a square's side, and the face's first column and row
-- with how many squares it spans.
local PICKERS = {
  inside = { spots = nine(false), across = 3, cell = 18, from = 0, span = 3 },
  outside = { spots = nine(true), across = 3, cell = 18, from = 1, span = 1 },
  tags = { spots = tags(), across = 5, cell = 12, from = 1, span = 3 },
}

-- The side of the picker called name, a PICKERS key.
function placepicker.size(name)
  local picker = PICKERS[name]
  return picker.across * (picker.cell + GAP) - GAP
end

-- The picker called name at x, y on parent. onPick(id) runs with the place clicked. Returns show(id), which marks one
-- dark gold in a gold edge.
function placepicker.create(parent, x, y, name, onPick)
  local picker, side = PICKERS[name], placepicker.size(name)
  local cell, step = picker.cell, picker.cell + GAP
  local canvas, box = draw.new(ui.Canvas, parent), draw.trim(parent, cell)
  draw.pos(canvas, x, y)
  draw.size(canvas, side, side)
  local hit = draw.hitArea(draw.rect(parent, W.bronze, x, y, side, side))
  draw.set(hit, "alpha", 0)
  draw.on(hit, "ONCLICK", function(_, cx, cy)
    for _, spot in ipairs(picker.spots) do
      if cx // step == spot.col and cy // step == spot.row then
        onPick(spot.id)
      end
    end
  end)
  local chosen = nil
  local function redraw()
    canvas:Clear()
    local faceAt, faceW = picker.from * step, picker.span * step - GAP
    paint.rect(canvas, faceAt, faceAt, faceW, faceW, draw.opaque(STONE))
    for _, spot in ipairs(picker.spots) do
      local left, top, picked = spot.col * step, spot.row * step, spot.id == chosen
      local edge, face = picked and W.accent or W.bronze, picked and W.pick or W.border
      paint.box(canvas, left, top, box, box, draw.opaque(edge), draw.opaque(face))
      if picked then
        paint.rect(canvas, left + 4, top + 4, box - 8, box - 8, draw.opaque(W.accent))
      end
    end
  end
  draw.onRecolour(canvas, redraw)
  return function(place)
    chosen = place
    if draw.stale(canvas, place) then
      redraw()
    end
  end
end

return placepicker
