-- The options window's list of an element's labels: a row for each, with a check box that shows it, its name, where
-- it sits and an arrow, and under the open row its settings: a picker of its nine places, steppers for its nudge
-- across and down and its size, its colour, and a check box that has its size and colour follow the Style page's.
-- One row is open at a time, the first to start, and a click on another row's name opens it, so the list keeps one
-- height. Built once per page; show redraws it from the settings.
local controls = require("src/controls")
local draw = require("src/draw")
local labels = require("src/labels")
local ruleform = require("src/ruleform")
local style = require("src/style")

local labeltable = {}

labeltable.ROW_H = 32
labeltable.OPEN_H = 148
local CHECK_X = 14
local NAME_X = 44
local PAD = 14
local CHECK = 20
local NUDGE_W = 100
local SIZE_W = 92
local SUMMARY_W = 120
-- The settings' second column, and the gap between a setting's name and its control.
local COLUMN_X = NAME_X + 76
local NAME_W = 52
local LINE_H = 34
local BUTTON_H = 28
-- Where Reset labels sits from the list's bottom left.
local RESET_AT = { x = 0, y = 12, w = 130 }

-- Each place's name, 1 to 9 across then down from the top left, for a closed row's summary.
local PLACE_NAMES = {
  "Top left",
  "Top",
  "Top right",
  "Left",
  "Centre",
  "Right",
  "Bottom left",
  "Bottom",
  "Bottom right",
}

-- The list's height for n labels.
function labeltable.height(n)
  return n * labeltable.ROW_H + labeltable.OPEN_H
end

-- The colour "hud" stands for in a label that follows the Style page.
function labeltable.hudRgb(saved)
  return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
end

local function nothing() end
-- The view of a page that does not scroll. One that does passes its own: wheel(c) scrolls it by the wheel over c,
-- lands(y, h) says whether the h pixels from y on parent show, edge(part) takes a { y, h, clip(clipped) } to clip while
-- it reaches past the view, and moved() runs after such parts moved.
local STILL = {
  wheel = nothing,
  lands = function()
    return true
  end,
  edge = nothing,
  moved = nothing,
}

-- The list w wide at x, y on parent, a row for each of rows, { id, label }. deps: { popup, the page's src/colourpicker;
-- saved = src/settings; get(id), a label's setting; set(id, field, value, unsaved), saving a field or only showing it,
-- and saying whether it changed; changed(), run after that; points(id, step), a label's points at the Style page's
-- size, step up from its role's; reset(), putting every label back; and what differs of hudRgb() and resetAt }.
-- Returns { h, show() }: its height, and its redraw from the settings.
function labeltable.create(parent, x, y, w, rows, deps, view)
  view = view or STILL
  local W = draw.WINDOW
  local wheel, lands = view.wheel, view.lands
  local open = 1
  local openRow
  local function openId()
    return rows[open].id
  end
  local function set(id, field, value, unsaved)
    if deps.set(id, field, value, unsaved) then
      deps.changed()
    end
  end
  local function save(field)
    return function(value, unsaved)
      set(openId(), field, value, unsaved)
    end
  end
  local function points(id)
    return deps.points(id, deps.saved.appearance().textStep)
  end
  -- The colour a label following the Style page takes.
  local function hudRgb()
    return deps.hudRgb and deps.hudRgb() or labeltable.hudRgb(deps.saved)
  end

  -- Each label's row, in a layer of its own so opening another row moves it in one write.
  local rowParts = {}
  for i, row in ipairs(rows) do
    local layer = draw.new(ui.Layer, parent)
    draw.size(layer, w, labeltable.ROW_H)
    local r = { layer = layer, top = 0 }
    r.bg = draw.hitArea(draw.rect(layer, i % 2 == 1 and W.row or W.rowAlt, 0, 0, w, labeltable.ROW_H))
    r.check = controls.check(layer, CHECK_X, (labeltable.ROW_H - CHECK) // 2, CHECK, function(ticked)
      set(row.id, "on", ticked)
    end)
    local textW = w - NAME_X - SUMMARY_W - 2 * PAD - 16
    r.name = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.TOPLEFT, NAME_X, 0, textW, labeltable.ROW_H)
    draw.set(r.name, "content", row.label)
    local summaryX = w - PAD - 16 - SUMMARY_W
    r.summary =
      draw.windowText(layer, draw.FONTS.small, ui.AlignMode.BOTTOMRIGHT, summaryX, 0, SUMMARY_W, labeltable.ROW_H)
    draw.set(r.summary, "rgb", W.mutedText)
    r.arrow = draw.windowText(layer, draw.FONTS.body, ui.AlignMode.CENTRE, w - PAD - 12, 0, 16, labeltable.ROW_H)
    draw.on(r.bg, "ONCLICK", function()
      if open ~= i and lands(r.top, labeltable.ROW_H) then
        openRow(i)
      end
    end)
    wheel(r.bg)
    wheel(r.check.check)
    rowParts[i] = r
  end

  -- The open row's settings, in a layer moved under it.
  local body = draw.new(ui.Layer, parent)
  draw.size(body, w, labeltable.OPEN_H)
  local bodyTop = 0
  wheel(draw.hitArea(draw.rect(body, W.panel, 0, 0, w, labeltable.OPEN_H)))
  local ring = draw.outline(parent, W.accent, 2)
  local function nameAt(label, nx, ny, nw)
    local t = draw.windowText(body, draw.FONTS.body, ui.AlignMode.TOPLEFT, nx, ny, nw, BUTTON_H)
    draw.set(t, "content", label)
  end
  nameAt("Place", NAME_X, 6, 70)
  local places = controls.places(body, NAME_X, 6 + BUTTON_H + 4, function(place)
    if lands(bodyTop + 6 + BUTTON_H + 4, controls.PLACES_W) then
      set(openId(), "place", place)
    end
  end)
  local nudge = labels.NUDGE
  nameAt("X", COLUMN_X, 6, 16)
  local across = controls.stepper(body, COLUMN_X + 18, 6, nudge.min, nudge.max, 1, save("x"), NUDGE_W)
  local downX = COLUMN_X + 18 + NUDGE_W + 14
  nameAt("Y", downX, 6, 16)
  local down = controls.stepper(body, downX + 18, 6, nudge.min, nudge.max, 1, save("y"), NUDGE_W)
  nameAt("Size", COLUMN_X, 6 + LINE_H, NAME_W)
  local sizeX = COLUMN_X + NAME_W
  local size = controls.stepper(body, sizeX, 6 + LINE_H, labels.SIZE.min, labels.SIZE.max, 1, save("size"), SIZE_W)
  nameAt("Colour", COLUMN_X, 6 + 2 * LINE_H, NAME_W)
  -- The page's popup, opened only while the open row's settings show.
  local popup = {
    shows = deps.popup.shows,
    openBeside = function(right, boxTop, bottom, setting)
      if lands(bodyTop + boxTop, bottom - boxTop) then
        deps.popup.openBeside(x + right, bodyTop + boxTop, bodyTop + bottom, setting)
      end
    end,
  }
  local colour = ruleform.swatch(body, sizeX, 6 + 2 * LINE_H, ruleform.PAD + ruleform.DROPDOWN_W, BUTTON_H, popup, {
    choices = labels.COLOURS,
    get = function()
      return deps.get(openId()).colour
    end,
    rgbOf = function(value)
      return labels.rgb(value) or hudRgb()
    end,
    set = save("colour"),
  })
  -- Ticked while both size and colour follow the Style page; ticking sets both, and unticking gives each the value
  -- it stood for.
  local matchY = 6 + 3 * LINE_H + (BUTTON_H - CHECK) // 2
  local match = controls.check(body, COLUMN_X, matchY, CHECK, function(ticked)
    local id = openId()
    set(id, "size", ticked and "hud" or points(id))
    set(id, "colour", ticked and "hud" or hudRgb())
  end)
  nameAt("Match style page (size and colour)", COLUMN_X + CHECK + 10, 6 + 3 * LINE_H, w - COLUMN_X - CHECK - 10 - PAD)
  for _, c in ipairs({ places.hit, colour.edge, match.check }) do
    wheel(c)
  end

  -- Each stepper's number field as the view's edge clips it.
  local fields = {}
  local steppers = { across, down, size }
  for i, stepper in ipairs(steppers) do
    fields[i] = { y = 0, h = stepper.fieldH, clip = stepper.clip }
    view.edge(fields[i])
    wheel(stepper.field)
    wheel(stepper.buttons[1])
    wheel(stepper.buttons[2])
  end

  -- Places the rows with the open one's settings under it, and the fields where they now sit.
  local function layout()
    local top = y
    for i, r in ipairs(rowParts) do
      r.top = top
      draw.pos(r.layer, x, top)
      top = top + labeltable.ROW_H
      if i == open then
        bodyTop = top
        draw.pos(body, x, top)
        draw.placeOutline(ring, x, top - labeltable.ROW_H, w, labeltable.ROW_H + labeltable.OPEN_H)
        top = top + labeltable.OPEN_H
      end
    end
    for i, stepper in ipairs(steppers) do
      fields[i].y = bodyTop + stepper.fieldY
    end
  end

  local function show()
    for i, row in ipairs(rows) do
      local r = rowParts[i]
      local setting = deps.get(row.id)
      r.check.show(setting.on)
      draw.set(r.summary, "content", setting.on and PLACE_NAMES[setting.place] or "Off")
      draw.set(r.arrow, "content", i == open and "v" or ">")
    end
    local setting = deps.get(openId())
    places.show(setting.place)
    across.show(setting.x)
    down.show(setting.y)
    local own = setting.size ~= "hud"
    size.show(own and setting.size or points(openId()))
    size.fade(not own)
    match.show(not own and setting.colour == "hud")
    colour.show()
  end

  -- Opens row i, closing the colour popup, which edits the label it opened on.
  function openRow(i)
    open = i
    deps.popup.close()
    layout()
    show()
    view.moved()
  end

  layout()
  local h = labeltable.height(#rows)
  if deps.reset ~= nil then
    local at = deps.resetAt or RESET_AT
    local resetY = y + h + at.y
    h = h + at.y + BUTTON_H
    wheel(controls.button(parent, "Reset labels", x + at.x, resetY, at.w, BUTTON_H, "dark", function(_, cy)
      if lands(resetY + cy, 1) then
        deps.popup.close()
        deps.reset()
        deps.changed()
      end
    end).bg)
  end
  return { h = h, show = show }
end

return labeltable
