-- The foot of the colour popup for a border's colour: the border's shape, its width, and whether it draws inside its
-- icon or bar or outside.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local tileborder = require("src/settings/tileborder")

local borderrows = {}

local set = draw.set

-- The space over the first row, a row's height with the gap under it, the labels' width, and a side's and a shape's
-- button's width.
local PAD, GAP = 10, 6
local ROW_H = 28
local LABEL_W, SIDE_W, SHAPE_W = 46, 68, 122

-- The height of the rows for a border, plain or not.
function borderrows.height(plain)
  return PAD + (plain and 1 or 2) * (ROW_H + GAP) - GAP
end

-- The rows at box, { x, y, w, h }, on a layer of their own over parent, for border, { get() giving the
-- src/settings/tileborder record it draws by, set(record), plain }, a plain one having a width alone. Returns { show(),
-- close() }, close coming before the layer is destroyed.
function borderrows.create(parent, box, border)
  local layer = draw.new(ui.Layer, parent)
  draw.pos(layer, box.x, box.y)
  draw.size(layer, box.w, box.h + 2)
  draw.rect(layer, draw.WINDOW.line, 0, 0, box.w, 1)
  local widthY = border.plain and PAD or PAD + ROW_H + GAP
  for label, y in pairs({ Shape = not border.plain and PAD or nil, Width = widthY }) do
    set(draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, 0, y, LABEL_W, ROW_H), "content", label)
  end
  local limits = tileborder.WIDTH
  local stepper = controls.stepper(layer, LABEL_W, widthY, limits.min, limits.max, 1, function(width)
    local held = border.get()
    border.set(tileborder.new(held.colour, width, held.outside, held.rounded))
  end, 100)
  local rows = { close = stepper.close }
  if border.plain then
    function rows.show()
      stepper.show(border.get().width)
    end
    return rows
  end
  -- Two options side by side up to the right edge at y, each w wide, running choose(i) as one is picked.
  local function pair(names, y, w, choose)
    local options, group = {}, controls.optionGroup(layer)
    for i, label in ipairs(names) do
      options[i] = controls.option(layer, label, box.w - (3 - i) * (w + 4) + 2, y, w, ROW_H, function()
        choose(i)
      end, group)
    end
    return options
  end
  local shapes = pair({ "Rounded", "Square" }, PAD, SHAPE_W, function(i)
    border.set(tileborder.shaped(border.get(), i == 1))
  end)
  local sides = pair({ "Inside", "Outside" }, widthY, SIDE_W, function(i)
    local held = border.get()
    border.set(tileborder.new(held.colour, held.width, i == 2, held.rounded))
  end)
  function rows.show()
    local shown = border.get()
    stepper.show(shown.width)
    controls.showOption(shapes[1], shown.rounded)
    controls.showOption(shapes[2], not shown.rounded)
    controls.showOption(sides[1], not shown.outside)
    controls.showOption(sides[2], shown.outside)
  end
  return rows
end

return borderrows
