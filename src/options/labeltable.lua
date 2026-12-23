-- The options window's list of an element's labels: a row for each, with a check box that shows it, its name, where
-- it sits and an arrow, and under the open row its settings: a picker of its nine places, for an icon's label whether
-- they are inside or outside the icon and how it aligns to it, steppers for its nudge across and down and its size, its
-- colour, and a check box that has its size and colour follow the Style page's.
-- One row is open at a time, the first to start, and a click on another row's name opens it, so the list keeps one
-- height. Built once per page; show redraws it from the settings.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local labels = require("src/settings/labels")
local style = require("src/settings/style")

local labeltable = {}

labeltable.ROW_H = 32
labeltable.OPEN_H = 148
local CHECK_X = 14
local NAME_X = 44
local PAD = 14
local CHECK = 20
local NUDGE_W = 100
local SIZE_W = 92
local SUMMARY_W = 140
-- The settings' second column, and the gap between a setting's name and its control.
local COLUMN_X = NAME_X + 76
local NAME_W = 52
local LINE_H = 34
local BUTTON_H = 28
-- The Inside and Outside buttons' width, where Align sits and its buttons' widths, and where Colour sits beside Size.
local SIDE_W = 84
local ALIGN_X = COLUMN_X + 188
local ALIGN_W = { left = 64, center = 72, right = 64 }
local OPTION_GAP = 2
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

-- Where setting puts its label, for a closed row's summary. icon is whether it can be outside.
local function placeName(setting, icon)
  if icon and setting.outside then
    return "Outside, " .. PLACE_NAMES[labels.shownPlace(setting)]:lower()
  end
  return PLACE_NAMES[setting.place]
end

-- The buttons at y on body that put the open label inside or outside its icon, and align one above or below it.
-- set(id, field, value) saves for openId(), and lands(h) is whether the click's row shows. Returns their click areas,
-- hits, and show(setting).
local function sideButtons(body, y, set, openId, lands)
  local row = { hits = {} }
  local sides, aligns, group = {}, {}, controls.optionGroup(body)
  local function option(label, x, w, field, value, frames)
    local o = controls.option(body, label, x, y, w, BUTTON_H, function()
      if lands(BUTTON_H) then
        set(openId(), field, value)
      end
    end, frames)
    row.hits[#row.hits + 1] = o.bg
    return o
  end
  sides[false] = option("Inside", COLUMN_X, SIDE_W, "outside", false)
  sides[true] = option("Outside", COLUMN_X + SIDE_W + OPTION_GAP, SIDE_W, "outside", true)
  local name = draw.windowText(body, draw.FONTS.body, ui.AlignMode.TOPLEFT, ALIGN_X, y, 44, BUTTON_H)
  draw.set(name, "content", "Align")
  local alignParts, x = { name, group.canvas }, ALIGN_X + 44
  for i, align in ipairs(labels.ALIGNS) do
    aligns[i] = option(align.label, x, ALIGN_W[align.id], "align", align.id, group)
    alignParts[#alignParts + 1], alignParts[#alignParts + 2] = aligns[i].bg, aligns[i].label
    x = x + ALIGN_W[align.id] + OPTION_GAP
  end

  function row.show(setting)
    for outside, o in pairs(sides) do
      controls.showOption(o, outside == setting.outside)
    end
    draw.hideAll(alignParts, not labels.aligns(setting))
    for i, align in ipairs(labels.ALIGNS) do
      controls.showOption(aligns[i], align.id == setting.align)
    end
  end

  return row
end

-- The list's height for n labels.
function labeltable.height(n)
  return n * labeltable.ROW_H + labeltable.OPEN_H
end

-- The colour "hud" stands for in a label that follows the Style page.
function labeltable.hudRgb(saved)
  return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
end

-- The list w wide at x, y on parent, a row for each of rows, { id, label }. deps: { popup, the page's
-- src/options/colourpicker; saved = src/settings/settings; get(id), a label's setting; set(id, field, value,
-- unsaved), saving a field or only showing it, and saying whether it changed; changed(), run after that; points(id,
-- step), a label's points at the Style page's size, step up from its role's; reset(), putting every label back; icon,
-- true where the labels are an icon's and can sit outside it; and what differs of hudRgb(), family(), the font the
-- labels draw in, "hud" for the Style page's, and resetAt }. Returns { h, show() }: its height, and its redraw from the
-- settings.
function labeltable.create(parent, x, y, w, rows, deps, view)
  view = view or form.STILL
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
  -- What a label with a size of its own draws in at size points, so its stepper passes over sizes that look the same.
  local function drawn(size)
    local family = deps.family and deps.family() or "hud"
    return labels.fontAt(family == "hud" and deps.saved.appearance().font or family, size)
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
  -- An icon's labels have a line more, so their colour goes beside their size.
  local sidesRow = deps.icon and sideButtons(body, 6, set, openId, function(h)
    return lands(bodyTop + 6, h)
  end) or nil
  local nudgeY = deps.icon and 6 + LINE_H or 6
  local nudge = labels.NUDGE
  nameAt("X", COLUMN_X, nudgeY, 16)
  local across = controls.stepper(body, COLUMN_X + 18, nudgeY, nudge.min, nudge.max, 1, save("x"), NUDGE_W)
  local downX = COLUMN_X + 18 + NUDGE_W + 14
  nameAt("Y", downX, nudgeY, 16)
  local down = controls.stepper(body, downX + 18, nudgeY, nudge.min, nudge.max, 1, save("y"), NUDGE_W)
  local sizeX, sizeY = COLUMN_X + NAME_W, nudgeY + LINE_H
  nameAt("Size", COLUMN_X, sizeY, NAME_W)
  local size = controls.stepper(body, sizeX, sizeY, labels.SIZE.min, labels.SIZE.max, 1, save("size"), SIZE_W, drawn)
  local colourX, colourY = deps.icon and ALIGN_X or COLUMN_X, 6 + 2 * LINE_H
  nameAt("Colour", colourX, colourY, NAME_W)
  -- The page's popup, opened only while the open row's settings show.
  local popup = {
    shows = deps.popup.shows,
    openBeside = function(right, boxTop, bottom, setting)
      if lands(bodyTop + boxTop, bottom - boxTop) then
        deps.popup.openBeside(x + right, bodyTop + boxTop, bodyTop + bottom, setting)
      end
    end,
  }
  local colour = form.swatch(body, colourX + NAME_W, colourY, popup, {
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
  for _, c in ipairs({ places.hit, colour.edge, match.check, table.unpack(sidesRow and sidesRow.hits or {}) }) do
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
      draw.set(r.summary, "content", setting.on and placeName(setting, deps.icon) or "Off")
      draw.set(r.arrow, "content", i == open and "v" or ">")
    end
    local setting = deps.get(openId())
    local outside = deps.icon and setting.outside
    places.show(outside and labels.shownPlace(setting) or setting.place, false, outside)
    if sidesRow ~= nil then
      sidesRow.show(setting)
    end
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

-- labeltable.create for group, a src/settings/savedappearance LABEL_GROUPS list, whose labels are saved with the
-- appearance. deps: { popup, saved, changed, hudRgb } as create takes them, and roles, the text role of each label by
-- id, "body" when nil. Returns its redraw.
function labeltable.element(parent, x, y, w, group, deps)
  local saved = deps.saved
  return labeltable.create(parent, x, y, w, group, {
    popup = deps.popup,
    saved = saved,
    changed = deps.changed,
    hudRgb = deps.hudRgb,
    get = function(id)
      return saved.appearance().labels[id]
    end,
    set = saved.setElementLabel,
    points = function(id, step)
      return style.ROLES[deps.roles[id] or "body"] + step
    end,
    reset = function()
      saved.resetElementLabels(group)
    end,
  }).show
end

return labeltable
