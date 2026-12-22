-- The Party page's picker of where a member's tags sit: a map of a cell with a square on every place they can start
-- from, beside the chosen place's name.
local draw = require("src/ui/draw")
local style = require("src/settings/style")
local tagplaces = require("src/data/tagplaces")

local tagmap = {}

local COLOURS = draw.WINDOW
local HEAD_H = 24
-- The map's squares, from one to the next, and the dot on the chosen one. The cell takes the middle three each way.
local SQUARE = 16
local STEP = 22
local DOT = 6
local MAP = 5 * STEP
local PAD = 14

-- A square's column and row on the map, 0 to 4, the cell's own from 1 to 3.
local function spot(place)
  local col, row = place.col + 1, place.row + 1
  if place.side == "left" or place.side == "right" then
    col = place.side == "left" and 0 or 4
  elseif place.side ~= nil then
    row = place.side == "top" and 0 or 4
  end
  return col, row
end

-- The map on parent at x, y, w wide with the chosen place's name. get() gives the id of the place, a
-- src/data/tagplaces one, and set(id) saves another. Returns its redraw.
function tagmap.create(parent, x, y, w, get, set)
  local head = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, y, w, HEAD_H)
  draw.set(head, "content", "Place")
  local mapY = y + HEAD_H + 4
  draw.rect(parent, style.FRAME_COLOURS.party, x + STEP - 1, mapY + STEP - 1, 3 * STEP - 4, 3 * STEP - 4)
  local squares = {}
  for i, place in ipairs(tagplaces.PLACES) do
    local col, row = spot(place)
    local left, top = x + col * STEP, mapY + row * STEP
    local square = {
      place = place,
      x = left,
      y = top,
      edge = draw.hitArea(draw.rect(parent, COLOURS.text, left, top, SQUARE, SQUARE)),
      face = draw.rect(parent, COLOURS.border, left + 1, top + 1, SQUARE - 2, SQUARE - 2),
    }
    draw.on(square.edge, "ONCLICK", function()
      set(place.id)
    end)
    squares[i] = square
  end
  local dot = draw.rect(parent, COLOURS.accentText, 0, 0, DOT, DOT)
  local wordsX = x + MAP + PAD
  local where =
    draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, wordsX, mapY + STEP, w - MAP - PAD, 2 * HEAD_H)
  local key =
    draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, wordsX, mapY + 3 * STEP + 4, w - MAP - PAD, HEAD_H)
  draw.set(key, "content", "Red is the cell")

  return function()
    for _, square in ipairs(squares) do
      local chosen = square.place.id == get()
      local inside = square.place.side == nil
      draw.set(square.edge, "rgb", chosen and COLOURS.accent or inside and COLOURS.text or COLOURS.bronze)
      draw.set(square.face, "rgb", chosen and COLOURS.accent or inside and COLOURS.border or COLOURS.popup)
      if chosen then
        draw.pos(dot, square.x + (SQUARE - DOT) // 2, square.y + (SQUARE - DOT) // 2)
        draw.set(where, "content", square.place.label)
      end
    end
  end
end

return tagmap
