-- Settings as a list of rows: each a shaded row with its label and, at its right end, a control that shows the row's
-- value and saves a change. The options window's pages describe their settings as rows and draw them here.
local colour = require("src/lib/colour")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local styling = require("src/settings/style")

local form = {}

local CONTROL_H = 28
local CHECK = 20
-- The space between a row's edge and its label or control.
form.PAD = 14
local PAD = form.PAD
-- The width of a dropdown and of a colour's box.
local BOX_W = 150
-- The side of the square of colour in a colour's box, and its gap from the colour's name.
local SQUARE, NAME_GAP = 16, 8
form.HEAD_H = 24
local HEAD_H = form.HEAD_H
-- The gap over a heading under rows.
local HEAD_GAP = 4
local COLUMN_GAP = 14

local function nothing() end
-- The view of a page that does not scroll. One that does passes its own: wheel(c) scrolls it by the wheel over c,
-- lands(y, h) says whether the h pixels from y on parent show, edge(part) takes a { y, h, clip(clipped) } to clip
-- while it reaches past the view, and moved() runs after such parts moved.
form.STILL = {
  wheel = nothing,
  lands = function()
    return true
  end,
  edge = nothing,
  moved = nothing,
}

-- A colour setting's src/settings/style healthLook while its colour changes with health, and a key that changes with
-- it, or nil and "". setting.health is { get(), set(value, unsaved) } for a src/lib/healthcolour value, or nil for a
-- colour that never changes with health.
function form.blend(setting)
  local look = setting.health and styling.healthLook(setting.health.get(), setting.rgbOf)
  if not look then
    return nil, ""
  end
  local key = {}
  for _, stops in ipairs({ look.left, look.missing }) do
    for _, stop in ipairs(stops) do
      key[#key + 1] = stop.at .. ":" .. stop.rgb
    end
    key[#key + 1] = "/"
  end
  return look, table.concat(key, " ")
end

-- What a colour setting's box calls value: its summary() when it gives one, a named colour's label, or its hex, with a
-- see-through colour as its opacity.
function form.colourName(setting, value)
  local summary = setting.summary and setting.summary()
  if summary then
    return summary
  end
  local id = colour.split(value)
  local choice = type(id) == "string" and styling.find(setting.choices, id)
  local opacity = colour.opacity(setting.rgbOf(value))
  if opacity < 100 and (not choice or id ~= value) then
    return (choice and "Style " or "") .. opacity .. "%"
  end
  return choice and choice.label or styling.formatHex(value)
end

-- A colour setting's box at left, top on parent, setting.boxW or BOX_W wide: a square of the colour, then its name in
-- the rest, or with plain the square alone, form.SWATCH across. A click opens popup, the page's
-- src/options/colourpicker, on setting. Returns { show(), edge }: show draws the setting's value, a colour that
-- changes with health as "By health" with the health left's colours over the missing health's, with a white edge while
-- the popup is open on it, and edge is the box that takes the click.
form.SWATCH = 26
function form.swatch(parent, left, top, popup, setting, plain)
  local W = draw.WINDOW
  local w, h = plain and form.SWATCH or setting.boxW or BOX_W, plain and form.SWATCH or CONTROL_H
  local side = plain and form.SWATCH - 4 or SQUARE
  local inset = (h - side) // 2
  local edge = draw.hitArea(draw.rect(parent, W.bronze, left, top, w, h))
  local name
  if not plain then
    draw.rect(parent, W.border, left + 1, top + 1, w - 2, h - 2)
    draw.rect(parent, W.text, left + inset - 1, top + inset - 1, side + 2, side + 2)
    local nameX = inset + side + NAME_GAP
    name = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, left + nameX, top, w - nameX - inset, h)
  end
  local fill = draw.new(ui.Canvas, parent)
  draw.pos(fill, left + inset, top + inset)
  draw.size(fill, side, side)
  local drawn = nil
  local function show()
    local value = setting.get()
    draw.set(edge, "rgb", popup.shows(setting) and W.ring or W.bronze)
    local look, key = form.blend(setting)
    key = setting.rgbOf(value) .. key
    if key ~= drawn then
      drawn = key
      fill:Clear()
      if look ~= nil then
        local half = side // 2
        draw.addBlend(fill, 0, 0, side, half, look.left)
        draw.addBlend(fill, 0, half, side, half, look.missing)
      else
        draw.addSwatch(fill, 0, 0, side, side, setting.rgbOf(value))
      end
    end
    if name ~= nil then
      draw.set(name, "content", look and "By health" or form.colourName(setting, value))
    end
  end
  draw.on(edge, "ONCLICK", function()
    popup.openBeside(left + w, top, top + h, setting, left)
    show()
  end)
  return { show = show, edge = edge }
end

-- The width of each of two columns across w.
function form.columnW(w)
  return (w - COLUMN_GAP) // 2
end

-- What builds each kind of row's control on parent. at is { y, h, right, top }: the row's top and height, its
-- control's right end and the top of one CONTROL_H tall. Each returns show(value), and fade(faded) where the kind
-- fades.
local KINDS = {}

function KINDS.check(parent, at, row, view)
  local check = controls.check(parent, at.right - CHECK, at.y + (at.h - CHECK) // 2, CHECK, row.set)
  view.wheel(check.check)
  return check.show, check.fade
end

-- limits: { min, max }, step, 1 when nil, and drawn(n), as controls.stepper takes it.
function KINDS.stepper(parent, at, row, view)
  local limits, left = row.limits, at.right - controls.STEPPER_W
  local stepper = controls.stepper(parent, left, at.top, limits.min, limits.max, row.step or 1, row.set, nil, row.drawn)
  for _, c in ipairs({ stepper.field, stepper.buttons[1], stepper.buttons[2] }) do
    view.wheel(c)
  end
  view.edge({ y = stepper.fieldY, h = stepper.fieldH, clip = stepper.clip })
  return stepper.show, stepper.fade
end

-- choices: { id, label } each, and boxW, BOX_W when nil. A list cannot tell where on it a click landed, so it hides
-- unless its whole row is in view.
function KINDS.dropdown(parent, at, row, view)
  local boxW = row.boxW or BOX_W
  local dropdown = controls.choices(parent, at.right - boxW, at.top, boxW, CONTROL_H, row.choices, row.set)
  view.edge({
    y = at.y,
    h = at.h,
    clip = function(clipped)
      draw.set(dropdown.list, "hidden", clipped)
    end,
  })
  return dropdown.show, dropdown.fade
end

-- A button boxW wide, BOX_W when nil, that reads get() and runs set() on a click.
function KINDS.button(parent, at, row, view)
  local boxW = row.boxW or BOX_W
  local button = controls.button(parent, "", at.right - boxW, at.top, boxW, CONTROL_H, "dark", function(_, cy)
    if view.lands(at.top + cy, 1) then
      row.set()
    end
  end)
  view.wheel(button.bg)
  return function(label)
    draw.set(button.label, "content", label)
  end
end

-- Text the player cannot change, which get() gives.
function KINDS.status(parent, at)
  local t = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.BOTTOMRIGHT, at.right - BOX_W, at.y, BOX_W, at.h)
  return function(content)
    draw.set(t, "content", content)
  end
end

-- choices: { id, label } each, a button side by side, optionW and gap, a button's width and the space between two,
-- and labels() giving every button's label in place of the choices' own, for labels that change.
function KINDS.options(parent, at, row, view)
  local group, options = controls.optionGroup(parent), {}
  for i, choice in ipairs(row.choices) do
    local left = at.right - (#row.choices - i + 1) * (row.optionW + row.gap) + row.gap
    options[i] = controls.option(parent, choice.label or "", left, at.top, row.optionW, CONTROL_H, function(_, cy)
      if view.lands(at.top + cy, 1) then
        row.set(choice.id)
      end
    end, group)
    view.wheel(options[i].bg)
  end
  return function(id)
    local labels = row.labels ~= nil and { row.labels() } or {}
    for i, choice in ipairs(row.choices) do
      draw.set(options[i].label, "content", labels[i] or choice.label)
      controls.showOption(options[i], choice.id == id)
    end
  end
end

-- The row is the popup's setting: choices, get, rgbOf and set, health for one that can change with health, border for a
-- border's, and summary() for what its box says in place of the colour's name. boxW is its box's width, BOX_W when nil.
function KINDS.colour(parent, at, row, view, popup)
  local swatch = form.swatch(parent, at.right - (row.boxW or BOX_W), at.top, popup, row)
  view.wheel(swatch.edge)
  return swatch.show
end

-- rows without the false ones, and with each list among them opened out.
local function flat(rows, out)
  out = out or {}
  for _, row in ipairs(rows) do
    if row and #row > 0 then
      flat(row, out)
    elseif row then
      out[#out + 1] = row
    end
  end
  return out
end

-- Draws rows down a column on parent. box: { x, y, w, rowH }, popup: the page's src/options/colourpicker, view:
-- form.STILL when nil. Returns { h, show() }. A false row is left out and a list of rows is opened out.
--
-- A row is { kind, label, get, set, faded } and what its kind takes. label is its text or a function giving it, get()
-- its value, set(value, unsaved) saves one or only shows it, and faded() says whether its setting has no effect. Its
-- control sits inset px in from the row's right end, 0 when nil, and beside is another row's control on its line. kind
-- is a KINDS name, nil for a label alone, "heading", "skip" for the room of count rows another form fills, or "foot",
-- whose build(y) builds what sits under the rows, which end at y, before their dropdowns, so an open list covers it.
function form.create(parent, box, popup, rows, view)
  view = view or form.STILL
  local x, w, rowH = box.x, box.w, box.rowH
  local shows, dropdowns = {}, {}
  local y, count = box.y, 0

  local function text(content, tx, ty, tw, th)
    local t = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, tx, ty, tw, th)
    draw.set(t, "content", content)
    return t
  end

  local function build(row, at)
    local show, fade = KINDS[row.kind](parent, at, row, view, popup)
    shows[#shows + 1] = function()
      show(row.get())
      if row.faded ~= nil then
        fade(row.faded())
      end
    end
  end

  local function addRow(row)
    count = count + 1
    draw.rect(parent, count % 2 == 1 and draw.WINDOW.row or draw.WINDOW.rowAlt, x, y, w, rowH)
    local changes = type(row.label) == "function"
    local label = text(changes and "" or row.label, x + PAD, y, w - 2 * PAD, rowH)
    if changes then
      shows[#shows + 1] = function()
        draw.set(label, "content", row.label())
      end
    end
    local control = row.kind ~= nil and row
    while control do
      local at = { y = y, h = rowH, right = x + w - PAD - (control.inset or 0), top = y + (rowH - CONTROL_H) // 2 }
      if control.kind == "dropdown" then
        dropdowns[#dropdowns + 1] = { control, at }
      else
        build(control, at)
      end
      control = control.beside
    end
    y = y + rowH
  end

  for _, row in ipairs(flat(rows)) do
    if row.kind == "heading" then
      y = y > box.y and y + HEAD_GAP or y
      draw.set(text(row.label, x, y, w, HEAD_H), "rgb", draw.WINDOW.accent)
      y, count = y + HEAD_H, 0
    elseif row.kind == "skip" then
      y, count = y + row.count * rowH, count + row.count
    elseif row.kind == "foot" then
      row.build(y)
    else
      addRow(row)
    end
  end
  -- The lowest first, so each list opens over the rows under it.
  for i = #dropdowns, 1, -1 do
    build(table.unpack(dropdowns[i]))
  end
  return {
    h = y - box.y,
    show = function()
      for _, show in ipairs(shows) do
        show()
      end
    end,
  }
end

-- Two forms side by side across box, with view and popup as form.create takes them. Returns { left, right, show() }:
-- the two forms and the redraw of both.
function form.columns(parent, box, popup, left, right, view)
  local columnW = form.columnW(box.w)
  local function column(x, rows)
    return form.create(parent, { x = x, y = box.y, w = columnW, rowH = box.rowH }, popup, rows, view)
  end
  local both = { left = column(box.x, left), right = column(box.x + columnW + COLUMN_GAP, right) }
  function both.show()
    both.left.show()
    both.right.show()
  end
  return both
end

-- Returns field(kind, label, name, row), which makes a row for one field of a record, out of row, what its kind
-- takes: get(name) gives a field's value and set(name, value, unsaved) saves it. row's own get or set stands in for
-- either.
function form.fields(get, set)
  return function(kind, label, name, row)
    row = row or {}
    row.kind, row.label = kind, label
    row.get = row.get or function()
      return get(name)
    end
    row.set = row.set or function(value, unsaved)
      set(name, value, unsaved)
    end
    return row
  end
end

-- form.fields over the appearance of saved, src/settings/settings, which runs changed() after each change.
function form.appearance(saved, changed)
  return form.fields(function(name)
    return saved.appearance()[name]
  end, function(name, value, unsaved)
    if saved.setAppearance(name, value, unsaved) then
      changed()
    end
  end)
end

return form
