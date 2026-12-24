-- Settings as rows down a column: each a shaded line with its name at the left and, at the right, a control that shows
-- its value and saves a change. src/options/rows says what a row holds. A row with more behind it has a gear, which
-- opens a popup of further rows.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local marks = require("src/ui/marks")
local placepicker = require("src/ui/placepicker")
local showrules = require("src/track/showrules")
local swatch = require("src/ui/swatch")
local util = require("src/lib/util")

local form = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
-- The space at a row's ends, beside its name, and between its gear and its control.
local PAD, GAP, GEAR_GAP = 8, 6, 2
local CONTROL_H, CHECK, GEAR = 26, 18, 24
form.HEAD_H = 24
-- The space over a heading that comes under rows.
form.HEAD_GAP = 6
-- The least width of a select list or a colour's box, and what a list takes besides its text.
local BOX_W, LIST_PAD = 110, 30
local BUTTON_PAD, FIELD_W = 20, 150
-- A combat style's toggle and swatch, and the gaps between them.
local TOGGLE_GAP, SWATCH_W, SWATCH_H, SWATCH_GAP = 3, 20, 22, 2
local BODY, ROW = draw.POINTS.body, draw.POINTS.row
local STYLE_ICONS = {
  necromancy = id.Sprite.SKILL_ICON_NECROMANCY_24PX,
  magic = id.Sprite.SKILL_ICON_MAGIC_24PX,
  ranged = id.Sprite.SKILL_ICON_RANGED_24PX,
  melee = id.Sprite.SKILL_ICON_ATTACK_24PX,
  defensive = id.Sprite.HITMARK_ICON_SKILL_DEFENCE,
}

-- The rows of list, as src/lib/util flat takes it, that would change something.
function form.live(list)
  local rows = {}
  for _, row in ipairs(util.flat(list)) do
    if not row.idle then
      rows[#rows + 1] = row
    end
  end
  return rows
end

-- What a form is built by: all that shows in row but its value.
local function shape(row)
  local parts = { row.kind, row.label, row.text or "", row.empty or "", row.picker or "", row.gear and "gear" or "" }
  for _, choice in ipairs(row.kind == "pick" and row.choices or {}) do
    parts[#parts + 1] = choice.label
  end
  return table.concat(parts, "\n")
end

-- The icon of a combat style, or of Defensive, side pixels square at x, y on parent.
local function styleIcon(parent, style, x, y, side)
  local icon = draw.new(ui.Sprite, parent)
  draw.pos(icon, x, y)
  draw.size(icon, side, side)
  if STYLE_ICONS[style] ~= nil then
    draw.icon(icon, STYLE_ICONS[style])
  end
  return icon
end

-- How each kind of row draws its control: h its height, w(row) its width, and build(parent, x, y, w, cell, popups),
-- which builds it and returns show(value) and, for one with a field, close(), run before it is destroyed. cell.row is
-- the row it shows at the time. opens marks a list that opens over the rows under it.
local KINDS = {}

-- What the longest label of choices takes at points beside pad, and no less than BOX_W.
local function boxWidth(choices, points, pad)
  local w = BOX_W
  for _, choice in ipairs(choices) do
    w = math.max(w, labels.windowWidth(choice.label, points) + pad)
  end
  return w
end

KINDS.tick = {
  h = CHECK,
  w = function()
    return CHECK
  end,
  build = function(parent, x, y, _, cell)
    return controls.check(parent, x, y, CHECK, function(ticked)
      cell.row.set(ticked)
    end).show
  end,
}

KINDS.number = {
  h = CONTROL_H,
  w = function()
    return controls.STEPPER_W
  end,
  build = function(parent, x, y, w, cell)
    local limits = cell.row.limits
    local stepper = controls.stepper(parent, x, y, limits.min, limits.max, limits.step or 1, function(n)
      cell.row.set(n)
    end, w, cell.row.drawn and function(n)
      return cell.row.drawn(n)
    end)
    return function(n)
      stepper.limit(cell.row.limits.min, cell.row.limits.max)
      stepper.show(n)
    end,
      stepper.close
  end,
}

KINDS.pick = {
  h = CONTROL_H,
  opens = true,
  w = function(row)
    return boxWidth(row.choices, BODY, LIST_PAD)
  end,
  build = function(parent, x, y, w, cell)
    return controls.choices(parent, x, y, w, CONTROL_H, cell.row.choices, function(id)
      cell.row.set(id)
    end).show
  end,
}

KINDS.colour = {
  h = CONTROL_H,
  w = function(row)
    return boxWidth(row.summaries or row.choices, ROW, swatch.PAD)
  end,
  build = function(parent, x, y, w, cell, popups)
    local show = swatch.create(parent, x, y, w, CONTROL_H, false, function()
      popups.colour(cell, x, y, w, CONTROL_H)
    end)
    return function()
      show(cell.row, popups.shows(cell))
    end
  end,
}

-- A small box for each of the row's gear() colours, with the icon of the combat style it is for.
KINDS.swatches = {
  h = SWATCH_H,
  w = function(row)
    return #row.gear() * (SWATCH_W + SWATCH_GAP) - SWATCH_GAP
  end,
  build = function(parent, x, y, _, cell, popups)
    local cells, shows = {}, {}
    for i, row in ipairs(cell.row.gear()) do
      local left = x + (i - 1) * (SWATCH_W + SWATCH_GAP)
      cells[i] = { row = row }
      shows[i] = swatch.create(parent, left, y, SWATCH_W, SWATCH_H, true, function()
        popups.colour(cells[i], left, y, SWATCH_W, SWATCH_H)
      end)
      styleIcon(parent, row.style, left + 2, y + 3, 16)
    end
    return function()
      for i, row in ipairs(cell.row.gear()) do
        cells[i].row = row
        shows[i](row, popups.shows(cells[i]))
      end
    end
  end,
}

-- A toggle for each combat style of the src/track/showrules rule that is the row's value.
KINDS.styles = {
  h = CONTROL_H,
  w = function()
    return #showrules.STYLES * (CONTROL_H + TOGGLE_GAP) - TOGGLE_GAP
  end,
  build = function(parent, x, y, _, cell)
    local toggles = {}
    for i, style in ipairs(showrules.STYLES) do
      local left = x + (i - 1) * (CONTROL_H + TOGGLE_GAP)
      local edge = draw.hitArea(draw.rect(parent, W.bronze, left, y, CONTROL_H, CONTROL_H))
      local face = draw.rect(parent, W.border, left + 1, y + 1, CONTROL_H - 2, CONTROL_H - 2)
      local icon = styleIcon(parent, style, left + 1, y + 1, CONTROL_H - 2)
      draw.on(edge, "ONCLICK", function()
        local rule = cell.row.get()
        cell.row.set(showrules.withStyle(rule, style, not showrules.hasStyle(rule, style)))
      end)
      toggles[style] = { edge = edge, face = face, icon = icon }
    end
    return function(rule)
      for style, toggle in pairs(toggles) do
        local on = showrules.hasStyle(rule, style)
        controls.paintChosen(toggle.edge, toggle.face, on, W.border, W.bronze)
        draw.set(toggle.icon, "alpha", on and 1 or 0.35)
      end
    end
  end,
}

KINDS.button = {
  h = CONTROL_H,
  w = function(row)
    return labels.windowWidth(row.text, ROW) + BUTTON_PAD
  end,
  build = function(parent, x, y, w, cell)
    local button = controls.button(parent, cell.row.text, x, y, w, CONTROL_H, "dark", function()
      cell.row.press()
    end)
    draw.set(button.label, "font", draw.FONTS.row)
  end,
}

-- Where a text or tags sit. The row's picker is a src/ui/placepicker one.
KINDS.places = {
  h = placepicker.size("tags"),
  w = function(row)
    return placepicker.size(row.picker)
  end,
  build = function(parent, x, y, _, cell)
    return placepicker.create(parent, x, y, cell.row.picker, function(place)
      cell.row.set(place)
    end)
  end,
}

-- A field for typed text of up to max characters, reading empty while there is none. What is typed is saved as it is
-- typed, and stays in the field as typed.
KINDS.field = {
  h = CONTROL_H,
  w = function()
    return FIELD_W
  end,
  build = function(parent, x, y, w, cell)
    local field = controls.inputField(parent, x, y, w, CONTROL_H, cell.row.max)
    draw.set(field, "emptyText", cell.row.empty)
    local known, closed = nil, false
    controls.onEdit(field, function(_, reason, typed)
      if reason == ui.InputFieldActionResult.CONTENT_CHANGE and not closed then
        cell.row.set(typed)
        known = cell.row.get()
      end
    end)
    return function(value)
      if value ~= known then
        known = value
        draw.set(field, "content", value)
      end
    end, function()
      closed = true
    end
  end,
}

-- Words the player cannot change.
KINDS.note = {
  h = CONTROL_H,
  w = function(row)
    return labels.windowWidth(row.text, ROW)
  end,
  build = function(parent, x, y, w, cell)
    draw.set(draw.windowText(parent, draw.FONTS.row, LEFT, x, y, w, CONTROL_H), "content", cell.row.text)
  end,
}

-- The heights of the rows taller than the rest: a place picker's, and a help row's, which is two lines of small text.
local TALL = { places = placepicker.size("tags") + 6, help = 36 }

-- How tall rows, with no headings among them, draw with most of them rowH tall.
function form.height(rows, rowH)
  local h = 0
  for _, row in ipairs(rows) do
    h = h + (TALL[row.kind] or rowH)
  end
  return h
end

-- Whether the gear of row shows: it has rows behind it, and its text or its look is not off.
local function hasGear(row, value)
  return value ~= false and value ~= "off" and #form.live(row.gear()) > 0
end

-- Draws rows, a form.live list, down parent from x, y, w wide, each rowH tall. A row of kind "heading" is a heading,
-- "help" its label alone in small text, and "more" a gear alone. popups, as src/options/rowpopups at gives it, opens
-- what is behind a gear or a colour, and found, optional, is the id or label of a row to mark. Returns { fits(rows),
-- show(rows), close() }: fits says whether rows look as those built do but for their values, show draws such rows, and
-- close is run before the form is destroyed.
function form.create(parent, x, y, w, rowH, rows, popups, found)
  local cells, opening, closes = {}, {}, {}
  local top, shaded = y, false

  local function text(content, font, ty, h)
    local t = draw.windowText(parent, font, LEFT, x + PAD, ty, w - 2 * PAD, h)
    draw.set(t, "content", content)
    return t
  end

  -- Builds the control of cell, whose row is h tall from ty, and its gear.
  local function addControl(cell, ty, h)
    local row, kind = cell.row, KINDS[cell.row.kind]
    local right, room = x + w - PAD, w - 2 * PAD - labels.windowWidth(row.label, ROW) - GAP
    local geared = row.gear ~= nil and row.kind ~= "colour" and row.kind ~= "swatches"
    if kind ~= nil then
      local controlW = math.min(kind.w(row), room - (geared and GEAR + GEAR_GAP or 0))
      right = right - controlW
      local function build()
        cell.show, closes[#closes + 1] = kind.build(parent, right, ty + (h - kind.h) // 2, controlW, cell, popups)
      end
      if kind.opens then
        opening[#opening + 1] = build
      else
        build()
      end
      right = right - GEAR_GAP
    end
    if geared then
      local left, gearY = right - GEAR, ty + (h - GEAR) // 2
      cell.gear = marks.button(parent, "gear", left, gearY, GEAR, W.accent, function()
        popups.gear(cell, left, gearY, GEAR, GEAR)
      end)
    end
  end

  for i, row in ipairs(rows) do
    local cell = { row = row, shape = shape(row) }
    cells[i] = cell
    if row.kind == "heading" then
      top, shaded = top > y and top + form.HEAD_GAP or top, false
      draw.set(text(row.label, draw.FONTS.body, top, form.HEAD_H), "rgb", W.accent)
      top = top + form.HEAD_H
    else
      local h, marked = TALL[row.kind] or rowH, found ~= nil and (row.id or row.label) == found
      if marked then
        draw.rect(parent, W.accent, x, top, w, h)
        draw.rect(parent, W.pick, x + 1, top + 1, w - 2, h - 2)
      else
        draw.rect(parent, shaded and W.rowAlt or W.row, x, top, w, h)
      end
      text(row.label, row.kind == "help" and draw.FONTS.small or draw.FONTS.row, top, h)
      if row.kind ~= "help" then
        addControl(cell, top, h)
      end
      top, shaded = top + h, not shaded
    end
  end
  -- The lowest first, so each list opens over the rows under it.
  for i = #opening, 1, -1 do
    opening[i]()
  end

  local built = {}

  function built.fits(others)
    if #others ~= #cells then
      return false
    end
    for i, cell in ipairs(cells) do
      if shape(others[i]) ~= cell.shape then
        return false
      end
    end
    return true
  end

  function built.show(others)
    for i, cell in ipairs(cells) do
      cell.row = others[i]
      local value = cell.row.get and cell.row.get()
      if cell.show ~= nil then
        cell.show(value)
      end
      if cell.gear ~= nil then
        cell.gear.hide(not hasGear(cell.row, value))
      end
    end
  end

  function built.close()
    for _, close in ipairs(closes) do
      close()
    end
  end

  built.show(rows)
  return built
end

return form
