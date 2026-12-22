-- The Tags tab of the options window's Party page: a map of a cell with a square on every place a member's tags can
-- start from, beside which way they grow, how many share a line and show, and their text size.
local controls = require("src/controls")
local draw = require("src/draw")
local ruleform = require("src/ruleform")
local savedparty = require("src/savedparty")
local style = require("src/style")
local tagplaces = require("src/tagplaces")

local tagstab = {}

local COLOURS = draw.WINDOW
local HEAD_H = 24
-- The map's squares, from one to the next, and the dot on the chosen one. The cell takes the middle three each way.
local SQUARE = 16
local STEP = 22
local DOT = 6
local MAP = 5 * STEP
local ROW_H = 34
local BUTTON_W = 116
local BUTTON_H = 28
local PAD = 14
local STEPPERS = {
  { field = "tagLine", label = "Tags before a new line" },
  { field = "tagMost", label = "Most shown, then +1" },
  { field = "tagSize", label = "Tag text size" },
}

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

-- Builds the tab on parent at x, y, its two columns columnW wide with gap between. save(field, value) saves one of the
-- chosen group size's settings. Returns { show(tier) }, which marks tier's settings, a src/party tier.
function tagstab.create(parent, x, y, columnW, gap, save)
  local head = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, y, columnW, HEAD_H)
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
      save("tagPlace", place.id)
    end)
    squares[i] = square
  end
  local dot = draw.rect(parent, COLOURS.accentText, 0, 0, DOT, DOT)
  local wordsX = x + MAP + PAD
  local where =
    draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, wordsX, mapY + STEP, columnW - MAP - PAD, 2 * HEAD_H)
  local key = draw.windowText(
    parent,
    draw.FONTS.small,
    ui.AlignMode.TOPLEFT,
    wordsX,
    mapY + 3 * STEP + 4,
    columnW - MAP - PAD,
    HEAD_H
  )
  draw.set(key, "content", "Red is the cell")

  local rightX = x + columnW + gap
  local function rowY(i)
    return y + (i - 1) * ROW_H
  end
  ruleform.row(parent, 1, rightX, rowY(1), columnW, ROW_H, "Grows")
  local group = controls.optionGroup(parent)
  local grows = {}
  for i, grow in ipairs({ "row", "column" }) do
    local left = rightX + columnW - PAD - (3 - i) * BUTTON_W - (2 - i) * 6
    grows[i] = controls.option(parent, "", left, rowY(1) + (ROW_H - BUTTON_H) // 2, BUTTON_W, BUTTON_H, function()
      save("tagGrow", grow)
    end, group)
    grows[i].id = grow
  end
  local steppers = {}
  for i, def in ipairs(STEPPERS) do
    ruleform.row(parent, i + 1, rightX, rowY(i + 1), columnW, ROW_H, def.label)
    local limits = savedparty.TIER_RANGES[def.field]
    local left = rightX + columnW - PAD - controls.STEPPER_W
    steppers[i] = controls.stepper(
      parent,
      left,
      rowY(i + 1) + (ROW_H - BUTTON_H) // 2,
      limits[1],
      limits[2],
      1,
      function(n)
        save(def.field, n)
      end
    )
  end

  local tab = {}
  function tab.show(tier)
    for _, square in ipairs(squares) do
      local chosen = square.place.id == tier.tagPlace
      local inside = square.place.side == nil
      draw.set(square.edge, "rgb", chosen and COLOURS.accent or inside and COLOURS.text or COLOURS.bronze)
      draw.set(square.face, "rgb", chosen and COLOURS.accent or inside and COLOURS.border or COLOURS.popup)
      if chosen then
        draw.pos(dot, square.x + (SQUARE - DOT) // 2, square.y + (SQUARE - DOT) // 2)
        draw.set(where, "content", square.place.label)
      end
    end
    local labels = { tagplaces.growLabels(tier.tagPlace) }
    for i, grow in ipairs(grows) do
      draw.set(grow.label, "content", labels[i])
      controls.showOption(grow, grow.id == tier.tagGrow)
    end
    for i, def in ipairs(STEPPERS) do
      steppers[i].show(tier[def.field])
    end
  end

  return tab
end

return tagstab
