-- Settings as rows down a column: each a shaded line with its name at the left and, at the right, a control that shows
-- its value and saves a change. src/options/rows says what a row holds. Every control ends where its row does, and all
-- but a check box, a place picker and a slider are controls.W by controls.H. A row with more behind it has a gear left
-- of its control, which opens a popup of further rows.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local id = require("src/data/gameids")
local marks = require("src/ui/marks")
local placepicker = require("src/ui/placepicker")
local showrules = require("src/track/showrules")
local slider = require("src/ui/slider")
local swatch = require("src/ui/swatch")
local util = require("src/lib/util")

local form = {}

local W = draw.WINDOW
local LEFT = ui.AlignMode.TOPLEFT
local PAD = controls.ROW_PAD
-- The size of a control but for a check box, a place picker and a slider.
local CONTROL_W, CONTROL_H = controls.W, controls.H
-- The side of a gear, and the space between it and its control.
local GEAR, GEAR_GAP = 24, 2
-- The heights of a row and of a heading, and the space over a heading that comes under rows, with which it is as tall
-- as a row, so that the rows of two columns stay level.
form.ROW_H, form.HEAD_GAP = 28, 4
local ROW_H, HEAD_H, HEAD_GAP = form.ROW_H, 24, form.HEAD_GAP
-- The sides of a combat style's icon on its toggle and on its swatch.
local TOGGLE_ICON, SWATCH_ICON = 22, 16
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

-- Runs build(i, x, w) for the ith of count boxes side by side that fill a control's width from x, each w wide.
local function split(x, count, build)
  local w = (CONTROL_W + controls.GAP) // count - controls.GAP
  for i = 1, count do
    build(i, x + (i - 1) * (CONTROL_W - w) // (count - 1), w)
  end
end

-- The icon of a combat style, or of Defensive, side pixels square in the middle of a box w wide at x, y on parent.
local function styleIcon(parent, style, x, y, w, side)
  local icon = draw.new(ui.Sprite, parent)
  draw.pos(icon, x + (w - side) // 2, y + (CONTROL_H - side) // 2)
  draw.size(icon, side, side)
  if STYLE_ICONS[style] ~= nil then
    draw.icon(icon, STYLE_ICONS[style])
  end
  return icon
end

-- How each kind of row draws its control: build(parent, x, y, cell, popups) builds it and returns show(value) and, for
-- one with a text field, a table with that as field, the slider itself for a src/ui/slider. cell.row is the row it
-- shows at the time. side(row) is that of a square one, w the width of one wider than the rest, and opens marks a list
-- that opens over the rows under it.
local KINDS = {}

KINDS.tick = {
  side = function()
    return controls.CHECK
  end,
  build = function(parent, x, y, cell)
    return controls.check(parent, x, y, function(ticked)
      cell.row.set(ticked)
    end).show
  end,
}

KINDS.number = {
  build = function(parent, x, y, cell)
    local limits = cell.row.limits
    local stepper = controls.stepper(parent, x, y, limits.min, limits.max, limits.step or 1, function(n)
      cell.row.set(n)
    end, cell.row.fontOf and function(n)
      return cell.row.fontOf(n)
    end)
    local function show(n)
      stepper.limit(cell.row.limits.min, cell.row.limits.max)
      stepper.show(n)
    end
    return show, stepper
  end,
}

KINDS.slider = {
  w = slider.W,
  build = function(parent, x, y, cell)
    local made = slider.withBox(parent, x, y, cell.row.limits, function(n)
      cell.row.set(n)
    end)
    return made.show, made
  end,
}

KINDS.pick = {
  opens = true,
  build = function(parent, x, y, cell)
    return controls.choices(parent, x, y, CONTROL_W, CONTROL_H, cell.row.choices, function(picked)
      cell.row.set(picked)
    end).show
  end,
}

KINDS.colour = {
  build = function(parent, x, y, cell, popups)
    local show = swatch.create(parent, x, y, CONTROL_W, CONTROL_H, false, function()
      popups.colour(cell, x, y, CONTROL_W, CONTROL_H)
    end)
    return function()
      show(cell.row, popups.shows(cell))
    end
  end,
}

-- A small box for each of the row's gear() colours, with the icon of the combat style it is for.
KINDS.swatches = {
  build = function(parent, x, y, cell, popups)
    local cells, shows, colours = {}, {}, cell.row.gear()
    split(x, #colours, function(i, left, w)
      cells[i] = { row = colours[i] }
      shows[i] = swatch.create(parent, left, y, w, CONTROL_H, true, function()
        popups.colour(cells[i], left, y, w, CONTROL_H)
      end)
      styleIcon(parent, colours[i].style, left, y, w, SWATCH_ICON)
    end)
    return function()
      for i, row in ipairs(cell.row.gear()) do
        cells[i].row = row
        shows[i](row, popups.shows(cells[i]))
      end
    end
  end,
}

-- A toggle for each combat style of the src/track/showrules rule that is the row's value, with a gold ring inside its
-- edge while it is on.
KINDS.styles = {
  build = function(parent, x, y, cell)
    local toggles = {}
    split(x, #showrules.STYLES, function(i, left, w)
      local style = showrules.STYLES[i]
      local edge = draw.hitArea(draw.rect(parent, W.bronze, left, y, w, CONTROL_H))
      local ring = draw.inside(parent, W.border, left, y, w, CONTROL_H)
      local face = draw.inside(parent, W.border, left, y, w, CONTROL_H, 2)
      local icon = styleIcon(parent, style, left, y, w, TOGGLE_ICON)
      draw.on(edge, "ONCLICK", function()
        local rule = cell.row.get()
        cell.row.set(showrules.withStyle(rule, style, not showrules.hasStyle(rule, style)))
      end)
      toggles[style] = { ring = ring, face = face, icon = icon }
    end)
    return function(rule)
      for style, toggle in pairs(toggles) do
        local on = showrules.hasStyle(rule, style)
        controls.paintChosen(toggle.ring, toggle.face, on, W.border)
        draw.set(toggle.icon, "alpha", on and 1 or 0.35)
      end
    end
  end,
}

KINDS.button = {
  build = function(parent, x, y, cell)
    local button = controls.button(parent, cell.row.text, x, y, CONTROL_W, CONTROL_H, "dark", function()
      cell.row.press()
    end)
    draw.set(button.label, "font", draw.FONTS.row)
  end,
}

-- Where a text or tags sit. The row's picker is a src/ui/placepicker one.
KINDS.places = {
  side = function(row)
    return placepicker.size(row.picker)
  end,
  build = function(parent, x, y, cell)
    return placepicker.create(parent, x, y, cell.row.picker, function(place)
      cell.row.set(place)
    end)
  end,
}

-- A field for typed text of up to max characters, reading empty while there is none. What is typed is saved as it is
-- typed, and stays in the field as typed.
KINDS.field = {
  build = function(parent, x, y, cell)
    local field = controls.inputField(parent, x, y, CONTROL_W, CONTROL_H, cell.row.max)
    draw.set(field, "emptyText", cell.row.empty)
    local known = nil
    controls.onEdit(field, function(_, reason, typed)
      if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
        cell.row.set(typed)
        known = cell.row.get()
      end
    end)
    local function show(value)
      if value ~= known then
        known = value
        draw.set(field, "content", value)
      end
    end
    return show, { field = field }
  end,
}

-- Words the player cannot change.
KINDS.note = {
  build = function(parent, x, y, cell)
    draw.set(draw.windowText(parent, draw.FONTS.row, LEFT, x + PAD, y, CONTROL_W, CONTROL_H), "content", cell.row.text)
  end,
}

-- The heights of the rows taller than the rest: a place picker's, and a help row's, which is two lines of small text.
local TALL = { places = placepicker.size("tags") + 6, help = 36 }

-- Where each of rows goes down from y, { top, h }, and where the last ends.
local function places(rows, y)
  local out = {}
  for i, row in ipairs(rows) do
    local heading = row.kind == "heading"
    local top = y + (heading and i > 1 and HEAD_GAP or 0)
    out[i] = { top = top, h = heading and HEAD_H or TALL[row.kind] or ROW_H }
    y = top + out[i].h
  end
  return out, y
end

-- How tall rows draw.
function form.height(rows)
  return select(2, places(rows, 0))
end

-- Whether the gear of row shows: it has rows behind it, and its text or its look is not off.
local function hasGear(row, value)
  return value ~= false and value ~= "off" and #form.live(row.gear()) > 0
end

-- Draws rows, a form.live list, down parent from x, y, w wide. popups, as src/options/rowpopups' forFormAt gives it,
-- opens what is behind a gear or a colour, and marked, optional, is the id or label of a row to mark, whose gold edge
-- goes a pixel past the rows. Returns the functions below with sliders, its src/ui/slider ones, and marked, where the
-- row marked goes down parent, { top, h }, or nil.
function form.create(parent, x, y, w, rows, popups, marked)
  local cells, opening, at = {}, {}, places(rows, y)
  local built = { sliders = {}, marked = nil }
  -- The rows with a text field, each { field, top, h }.
  local fields = {}

  -- Shades every other row under a heading, and then the one marked, whose edge covers a line of those beside it.
  local function shade()
    local alt = false
    for i, row in ipairs(rows) do
      if row.kind == "heading" then
        alt = false
      else
        draw.rect(parent, alt and W.rowAlt or W.row, x, at[i].top, w, at[i].h)
        alt = not alt
        if marked ~= nil and (row.id or row.label) == marked then
          built.marked = at[i]
        end
      end
    end
    local found = built.marked
    if found ~= nil then
      draw.inside(parent, W.accent, x, found.top, w, found.h, -1)
      draw.rect(parent, W.pick, x, found.top, w, found.h)
    end
  end

  local function text(content, font, ty, h)
    local t = draw.windowText(parent, font, LEFT, x + PAD, ty, w - 2 * PAD, h)
    draw.set(t, "content", content)
    return t
  end

  -- Builds the control of cell, whose row is h tall from ty, and its gear.
  local function addControl(cell, ty, h)
    local row, kind = cell.row, KINDS[cell.row.kind]
    local gearX, gearY = x + w - GEAR, ty + (h - GEAR) // 2
    if kind ~= nil then
      local side = kind.side and kind.side(row)
      local left, controlY = x + w - (side or kind.w or CONTROL_W), ty + (h - (side or CONTROL_H)) // 2
      local function build()
        local made
        cell.show, made = kind.build(parent, left, controlY, cell, popups)
        if made ~= nil then
          fields[#fields + 1] = { field = made.field, top = ty, h = h }
          built.sliders[#built.sliders + 1] = made.hold and made
        end
      end
      if kind.opens then
        opening[#opening + 1] = build
      else
        build()
      end
      gearX = left - GEAR_GAP - GEAR
    end
    if row.gear ~= nil and row.kind ~= "colour" and row.kind ~= "swatches" then
      cell.gear = marks.button(parent, "gear", gearX, gearY, GEAR, W.accent, function()
        popups.gear(cell, x, ty, h)
      end)
    end
  end

  shade()
  for i, row in ipairs(rows) do
    local top, h = at[i].top, at[i].h
    cells[i] = { row = row, shape = shape(row) }
    if row.kind == "heading" then
      draw.set(text(row.label, draw.FONTS.body, top, h), "rgb", W.accent)
    elseif row.kind == "help" then
      text(row.label, draw.FONTS.small, top, h)
    else
      text(row.label, draw.FONTS.row, top, h)
      addControl(cells[i], top, h)
    end
  end
  -- The lowest first, so each list opens over the rows under it.
  for i = #opening, 1, -1 do
    opening[i]()
  end

  -- Whether others look as the rows built do but for their values.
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

  -- Draws others, which fit.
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

  -- Shows only the text fields of rows wholly between top and bottom down parent, for a parent that scrolls: the client
  -- draws a field's text past the edge of the layer that cuts it.
  function built.showFields(top, bottom)
    for _, each in ipairs(fields) do
      draw.set(each.field, "hidden", each.top < top or each.top + each.h > bottom)
    end
  end

  -- Run before parent is destroyed.
  function built.close()
    for _, each in ipairs(built.sliders) do
      each.close()
    end
  end

  built.show(rows)
  return built
end

return form
