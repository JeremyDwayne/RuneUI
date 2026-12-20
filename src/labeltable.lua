-- The options window's table of an element's labels: one row for each, with a check box that shows it, its name,
-- a picker of its nine places, steppers for its nudge across and down and its size, and its colour. Built once per
-- page; show redraws it from the settings.
local controls = require("src/controls")
local draw = require("src/draw")
local labels = require("src/labels")
local ruleform = require("src/ruleform")

local labeltable = {}

labeltable.HEAD_H = 22
labeltable.ROW_H = 40
-- Each column's left edge from the table's, and a stepper's width. The colour sits at the row's right end.
local CHECK_X = 14
local NAME_X = 44
local NAME_W = 124
local PLACE_X = 172
local STEPPER_W = 104
local ACROSS_X = 212
local DOWN_X = 322
local SIZE_X = 432
local CHECK = 20
local BUTTON_H = 28
local HEADS = { { "Show", 6 }, { "Label", NAME_X }, { "Place", PLACE_X }, { "Across", ACROSS_X }, { "Down", DOWN_X } }

-- The table w wide at x, y on parent, a row for each of rows, { id, label } in order. deps: { popup, the page's
-- src/colourpicker; value(id), the label's src/labels setting; set(id, field, value, preview), saving one field, or
-- with preview showing it unsaved; points(id), the points the label draws at while it follows the Style page;
-- hudRgb(), the colour "hud" stands for; recent() and addRecent(rgb), the recent custom colours }. Returns { show,
-- h }: show() draws every row from its setting, writing only what changed, and h is the table's height.
function labeltable.create(parent, x, y, w, rows, deps)
  local W = draw.WINDOW
  local function head(label, left)
    local t = draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, x + left, y, 100, labeltable.HEAD_H)
    draw.set(t, "content", label)
  end
  for _, h in ipairs(HEADS) do
    head(h[1], h[2])
  end
  head("Size", SIZE_X)
  head("Colour", w - 14 - ruleform.DROPDOWN_W)

  local shows = {}
  for i, row in ipairs(rows) do
    local id = row.id
    local top = y + labeltable.HEAD_H + (i - 1) * labeltable.ROW_H
    local mid = top + (labeltable.ROW_H - BUTTON_H) // 2
    draw.rect(parent, i % 2 == 1 and W.row or W.rowAlt, x, top, w, labeltable.ROW_H)
    local function save(field)
      return function(value)
        deps.set(id, field, value)
      end
    end
    local check = controls.check(parent, x + CHECK_X, top + (labeltable.ROW_H - CHECK) // 2, CHECK, save("on"))
    local name =
      draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x + NAME_X, top, NAME_W, labeltable.ROW_H)
    draw.set(name, "content", row.label)
    local places =
      controls.places(parent, x + PLACE_X, top + (labeltable.ROW_H - controls.PLACES_W) // 2, save("place"))
    local nudge = labels.NUDGE
    local across = controls.stepper(parent, x + ACROSS_X, mid, nudge.min, nudge.max, 1, save("x"), STEPPER_W)
    local down = controls.stepper(parent, x + DOWN_X, mid, nudge.min, nudge.max, 1, save("y"), STEPPER_W)
    local size = controls.stepper(parent, x + SIZE_X, mid, labels.SIZE.min, labels.SIZE.max, 1, save("size"), STEPPER_W)
    local colour = ruleform.swatch(parent, x, top, w, labeltable.ROW_H, deps.popup, {
      choices = labels.COLOURS,
      value = function()
        return deps.value(id).colour
      end,
      rgbOf = function(value)
        return labels.rgb(value) or deps.hudRgb()
      end,
      preview = function(value)
        deps.set(id, "colour", value, true)
      end,
      commit = function(value)
        if type(value) == "number" then
          deps.addRecent(value)
        end
        deps.set(id, "colour", value)
      end,
      recent = deps.recent,
    })
    shows[i] = function()
      local setting = deps.value(id)
      check.show(setting.on)
      places.show(setting.place)
      across.show(setting.x)
      down.show(setting.y)
      local own = setting.size ~= "hud"
      size.show(own and setting.size or deps.points(id), not own and "HUD" or nil)
      colour.show()
    end
  end

  return {
    h = labeltable.HEAD_H + #rows * labeltable.ROW_H,
    show = function()
      for _, show in ipairs(shows) do
        show()
      end
    end,
  }
end

return labeltable
