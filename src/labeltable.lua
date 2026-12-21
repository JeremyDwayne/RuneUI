-- The options window's table of an element's labels: one row for each, with a check box that shows it, its name,
-- a picker of its nine places, steppers for its nudge across and down and its size, a check box that has its size
-- follow the Style page's, and its colour. Built once per page; show redraws it from the settings.
local controls = require("src/controls")
local draw = require("src/draw")
local labels = require("src/labels")
local ruleform = require("src/ruleform")

local labeltable = {}

labeltable.HEAD_H = 22
labeltable.ROW_H = 40
-- The check box and name from the table's left edge; the colour box ends PAD from its right, and every other column
-- sits GAP left of the one after it, so a narrow table narrows only the name.
local CHECK_X = 14
local NAME_X = 44
local PAD = 14
local GAP = 4
local NUDGE_W = 100
local SIZE_W = 92
local HUD_W = 28
local CHECK = 20
local BUTTON_H = 28

-- The table w wide at x, y on parent, a row for each of rows, { id, label } in order. deps: { popup, the page's
-- src/colourpicker; value(id), the label's src/labels setting; set(id, field, value, preview), saving one field, or
-- with preview showing it unsaved; points(id), the points the label draws at while it follows the Style page;
-- hudRgb(), the colour "hud" stands for; recent() and addRecent(rgb), the recent custom colours }, and on a page that
-- scrolls { wheel(c), which scrolls the page by the wheel over c; lands(top, h), whether a row from top h tall on
-- parent shows, else a click on its place or colour does nothing }. Returns { show, h, fields }: show() draws every
-- row from its setting, writing only what changed, h is the table's height, and fields lists each stepper's number
-- field as { y, h, clip(clipped) }, its top on parent, height and clip, for a page that clips them.
function labeltable.create(parent, x, y, w, rows, deps)
  local W = draw.WINDOW
  local colourX = w - PAD - ruleform.DROPDOWN_W
  local hudX = colourX - GAP - HUD_W
  local sizeX = hudX - GAP - SIZE_W
  local downX = sizeX - GAP - NUDGE_W
  local acrossX = downX - GAP - NUDGE_W
  local placeX = acrossX - GAP - controls.PLACES_W
  local wheel = deps.wheel or function() end
  local function lands(top)
    return deps.lands == nil or deps.lands(top, labeltable.ROW_H)
  end
  local function head(label, left)
    local t = draw.windowText(parent, draw.FONTS.small, ui.AlignMode.TOPLEFT, x + left, y, 100, labeltable.HEAD_H)
    draw.set(t, "content", label)
  end
  for _, h in ipairs({
    { "Show", 6 },
    { "Label", NAME_X },
    { "Place", placeX },
    { "Across", acrossX },
    { "Down", downX },
    { "Size", sizeX },
    { "HUD", hudX + 4 },
    { "Colour", colourX },
  }) do
    head(h[1], h[2])
  end

  local shows = {}
  local fields = {}
  for i, row in ipairs(rows) do
    local id = row.id
    local top = y + labeltable.HEAD_H + (i - 1) * labeltable.ROW_H
    local mid = top + (labeltable.ROW_H - BUTTON_H) // 2
    local checkY = top + (labeltable.ROW_H - CHECK) // 2
    draw.rect(parent, i % 2 == 1 and W.row or W.rowAlt, x, top, w, labeltable.ROW_H)
    local function save(field)
      return function(value)
        deps.set(id, field, value)
      end
    end
    local check = controls.check(parent, x + CHECK_X, checkY, CHECK, save("on"))
    local name = draw.windowText(
      parent,
      draw.FONTS.body,
      ui.AlignMode.TOPLEFT,
      x + NAME_X,
      top,
      placeX - GAP - NAME_X,
      labeltable.ROW_H
    )
    draw.set(name, "content", row.label)
    local places = controls.places(
      parent,
      x + placeX,
      top + (labeltable.ROW_H - controls.PLACES_W) // 2,
      function(place)
        if lands(top) then
          deps.set(id, "place", place)
        end
      end
    )
    local nudge = labels.NUDGE
    local across = controls.stepper(parent, x + acrossX, mid, nudge.min, nudge.max, 1, save("x"), NUDGE_W)
    local down = controls.stepper(parent, x + downX, mid, nudge.min, nudge.max, 1, save("y"), NUDGE_W)
    local size = controls.stepper(parent, x + sizeX, mid, labels.SIZE.min, labels.SIZE.max, 1, save("size"), SIZE_W)
    local hud = controls.check(parent, x + hudX + (HUD_W - CHECK) // 2, checkY, CHECK, function(ticked)
      deps.set(id, "size", ticked and "hud" or deps.points(id))
    end)
    -- The page's popup, opened only while the row shows.
    local popup = {
      shows = deps.popup.shows,
      openBeside = function(right, boxTop, bottom, setting)
        if lands(top) then
          deps.popup.openBeside(right, boxTop, bottom, setting)
        end
      end,
    }
    local colour = ruleform.swatch(parent, x, top, w, labeltable.ROW_H, popup, {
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
    for _, c in ipairs({ check.check, places.hit, hud.check, colour.edge }) do
      wheel(c)
    end
    for _, stepper in ipairs({ across, down, size }) do
      fields[#fields + 1] = { y = stepper.fieldY, h = stepper.fieldH, clip = stepper.clip }
      wheel(stepper.field)
      wheel(stepper.buttons[1])
      wheel(stepper.buttons[2])
    end
    shows[i] = function()
      local setting = deps.value(id)
      check.show(setting.on)
      places.show(setting.place)
      across.show(setting.x)
      down.show(setting.y)
      local own = setting.size ~= "hud"
      size.show(own and setting.size or deps.points(id))
      size.fade(not own)
      hud.show(not own)
      colour.show()
    end
  end

  return {
    h = labeltable.HEAD_H + #rows * labeltable.ROW_H,
    fields = fields,
    show = function()
      for _, show in ipairs(shows) do
        show()
      end
    end,
  }
end

return labeltable
