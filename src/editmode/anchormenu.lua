-- Edit mode's anchor popup: a dashed sketch of an element's target with a spot on each side for each alignment, the one
-- it is anchored at marked, and under it the anchor's spacing and slide, and buttons that change its target or remove
-- it. Until a spot is chosen only the sketch shows.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local layout = require("src/lib/layout")
local util = require("src/lib/util")

local anchormenu = {}

local set = draw.set
local rect = draw.rect
local text = draw.text
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.COLOURS

local W, H = 264, 266
-- The popup's height while only the sketch shows.
local SKETCH_ONLY_H = 156
local PAD = 12
-- The most characters of the title that surely fit beside the close X.
local TITLE_MAX = 28
-- The target's sketch, and the spots around it.
local SKETCH_X, SKETCH_Y, SKETCH_W, SKETCH_H = 74, 62, 116, 58
local SPOT_W, SPOT_H, SPOT_GAP = 28, 18, 6
local DOT = 6
-- The rows of the anchor's distances from its target, by the field each changes, and how far they go.
local ROWS = { { field = "gap", label = "Spacing", y = 158 }, { field = "offset", label = "Slide", y = 190 } }
local ROW_H = 28
local FAR = 2000
local BUTTON_Y, BUTTON_W, BUTTON_H = 228, 118, 26

-- Spots: a column of three beside each of the sketch's left and right sides, a row of three above and below it.
local SPOTS = {}
for _, side in ipairs({ "left", "right", "top", "bottom" }) do
  for i, align in ipairs(layout.ALIGNS[side]) do
    local spot = { side = side, align = align }
    if side == "left" or side == "right" then
      spot.x = side == "left" and SKETCH_X - SPOT_GAP - SPOT_W or SKETCH_X + SKETCH_W + SPOT_GAP
      spot.y = SKETCH_Y + (i - 1) * (SKETCH_H - SPOT_H) // 2
    else
      spot.x = SKETCH_X + (i - 1) * (SKETCH_W - SPOT_W) // 2
      spot.y = side == "top" and SKETCH_Y - SPOT_GAP - SPOT_H or SKETCH_Y + SKETCH_H + SPOT_GAP
    end
    SPOTS[#SPOTS + 1] = spot
  end
end

-- deps: { hover(spot) with the hovered { side, align }, or nil once the cursor leaves it; choose(spot) as one is
-- clicked; change(field, value) for the anchor's gap or offset; retarget(), remove() and close() for its buttons }.
-- Returns a src/editmode/popups popup, hidden, with show(title, target, anchor), which names the popup and the sketch
-- and marks anchor, or shows only the sketch for nil, hide() and destroy().
function anchormenu.create(root, deps)
  local layer = draw.new(ui.Layer, root)
  set(layer, "hidden", true)
  local menu = { layer = layer, w = W, h = H }
  local edge = rect(layer, COLOURS.border, 0, 0, W, H)
  local face = hitArea(rect(layer, COLOURS.popup, 1, 1, W - 2, H - 2))
  local title = text(layer, FONTS.body, ui.AlignMode.TOPLEFT, PAD, 6, W - 2 * PAD - controls.CLOSE_SIZE, 22)
  controls.closeButton(layer, W - PAD - controls.CLOSE_SIZE, 7, deps.close)

  local sketch = draw.new(ui.Canvas, layer)
  draw.pos(sketch, SKETCH_X, SKETCH_Y)
  draw.size(sketch, SKETCH_W, SKETCH_H)
  draw.dashedBox(sketch, SKETCH_W, SKETCH_H, 1, draw.opaque(COLOURS.dimText))
  local sketchName = text(layer, FONTS.small, ui.AlignMode.CENTRE, SKETCH_X, SKETCH_Y, SKETCH_W, SKETCH_H)
  set(sketchName, "rgb", COLOURS.dimText)

  -- The anchor shown, or nil, and the spot under the cursor.
  local shown, hovered = nil, nil
  local spots = {}
  local dot

  local function isChosen(spot)
    return shown ~= nil and shown.side == spot.side and shown.align == spot.align
  end

  -- Paints the spots: the anchor's teal inside a thick white edge with a dark dot, the hovered one light.
  local function paint()
    set(dot, "hidden", shown == nil)
    for _, s in ipairs(spots) do
      local chosen, hot = isChosen(s.spot), s.spot == hovered
      local inset = chosen and 2 or 1
      set(s.edge, "rgb", chosen and COLOURS.highlight or hot and COLOURS.border or COLOURS.spotEdge)
      set(s.fill, "rgb", chosen and COLOURS.accent or hot and COLOURS.chip or COLOURS.button)
      draw.pos(s.fill, s.spot.x + inset, s.spot.y + inset)
      draw.size(s.fill, SPOT_W - 2 * inset, SPOT_H - 2 * inset)
      if chosen then
        draw.pos(dot, s.spot.x + (SPOT_W - DOT) // 2, s.spot.y + (SPOT_H - DOT) // 2)
      end
    end
  end

  local function hover(spot)
    hovered = spot
    paint()
    deps.hover(spot)
  end

  for i, spot in ipairs(SPOTS) do
    local s = {
      spot = spot,
      edge = hitArea(rect(layer, COLOURS.spotEdge, spot.x, spot.y, SPOT_W, SPOT_H)),
      fill = rect(layer, COLOURS.button, spot.x + 1, spot.y + 1, SPOT_W - 2, SPOT_H - 2),
    }
    on(s.edge, "ONMOUSEOVER", function()
      hover(spot)
    end)
    on(s.edge, "ONMOUSELEAVE", function()
      if hovered == spot then
        hover(nil)
      end
    end)
    on(s.edge, "ONCLICK", function()
      deps.choose(spot)
    end)
    spots[i] = s
  end
  dot = rect(layer, COLOURS.accentText, 0, 0, DOT, DOT)

  -- What shows only with an anchor, in a layer of its own.
  local own = draw.new(ui.Layer, layer)
  draw.pos(own, 0, 0)
  local steppers = {}
  for _, row in ipairs(ROWS) do
    set(text(own, FONTS.small, ui.AlignMode.TOPLEFT, PAD, row.y, 70, ROW_H), "content", row.label)
    steppers[row.field] = controls.stepper(own, 88, row.y, -FAR, FAR, 1, function(value)
      deps.change(row.field, value)
    end, 130)
    set(text(own, FONTS.small, ui.AlignMode.TOPLEFT, 224, row.y, 24, ROW_H), "content", "px")
  end
  controls.button(own, "Change target", PAD, BUTTON_Y, BUTTON_W, BUTTON_H, "edged", deps.retarget)
  controls.button(own, "Remove anchor", W - PAD - BUTTON_W, BUTTON_Y, BUTTON_W, BUTTON_H, "edged", deps.remove)

  function menu.show(name, target, anchor)
    shown = anchor
    menu.h = anchor ~= nil and H or SKETCH_ONLY_H
    set(title, "content", util.cut(name .. " to " .. target, TITLE_MAX))
    set(sketchName, "content", target)
    paint()
    set(own, "hidden", anchor == nil)
    if anchor ~= nil then
      for field, stepper in pairs(steppers) do
        stepper.show(anchor[field])
      end
    end
    draw.size(layer, W, menu.h)
    draw.size(own, W, menu.h)
    draw.size(edge, W, menu.h)
    draw.size(face, W - 2, menu.h - 2)
    set(layer, "hidden", false)
  end

  function menu.hide()
    hovered = nil
    set(layer, "hidden", true)
  end

  function menu.destroy()
    layer:Destroy()
  end

  return menu
end

return anchormenu
