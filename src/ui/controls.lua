-- Controls for the options window and edit mode, built on src/ui/draw: buttons, text and number fields, steppers,
-- choice buttons and the close X, and the game's own button, check box and select list, which cost one component each.
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local paint = require("src/ui/paint")
local util = require("src/lib/util")

local styled = draw.styled

local controls = {}

-- The size of a setting's control, the same whatever its kind, so that they line up down a column and along a line, and
-- the space between the parts of one.
controls.W, controls.H, controls.GAP = 160, 26, 4
-- How far in from the end of its shaded row a name starts. What is clicked goes right to the end.
controls.ROW_PAD = 6
-- The side of a check box, as the client draws its frame.
controls.CHECK = 16
-- The height of a heading with the space under it.
controls.HEAD_H = 26

-- What a list shows before its first show. nil is the id of a choice, so it cannot stand for none.
local NOTHING = {}
-- What a list keeps at its right for its arrow.
local ARROW_W = 30

-- The font that the stylesheets below give the text of a game control.
local STYLED_FONT = id.Font.NOTOSANS_12

local function writeText(c, text)
  text.font = draw.fontOn(c, STYLED_FONT)
  text.alignVertical = ui.AlignMode.CENTRE
end

-- Has c, a game control on a layer at another scale, write its text in the size for it and centred down it, where part
-- names the property that holds how it does. At 100% it writes as its stylesheet has it, as it does at any scale if the
-- client refuses this.
local function sizeText(c, part)
  if draw.scaleOf(c) ~= 1 then
    pcall(writeText, c, c[part])
  end
  return c
end

-- Has the entries of list's open menu, on a layer at another scale, take the height for it.
local function sizeEntries(list)
  if draw.scaleOf(list) ~= 1 then
    list.entryHeight = draw.pixels(list, list.entryHeight)
  end
end

-- Button fills: normal and hover colours, dark text for the bright ones, and an edge colour for the edged ones.
-- plain, edged and accent suit edit mode; dark suits the options window.
local FILLS = {
  plain = { draw.COLOURS.button, draw.COLOURS.buttonHover },
  edged = { draw.COLOURS.button, draw.COLOURS.buttonHover, edge = draw.COLOURS.spotEdge },
  accent = { draw.COLOURS.accent, draw.COLOURS.accentHover, dark = draw.COLOURS.accentText },
  dark = { draw.WINDOW.button, draw.WINDOW.buttonHover, edge = draw.WINDOW.bronze, text = draw.WINDOW.text },
}

-- A flat button with a centred label that lightens on hover. fill names a FILLS entry, plain when nil. An edged
-- fill draws a 1px edge inside the button's box. onClick() runs on a click. Returns { bg, label, group }: bg is the
-- hit area, and group, a draw.group of every part, moves and hides the button.
function controls.button(parent, label, x, y, w, h, fill, onClick)
  local colours = FILLS[fill or "plain"]
  local normal = colours[1]
  local hover = colours[2]
  local group = draw.group()
  local bg = group.add(draw.hitArea(draw.rect(parent, colours.edge or normal, x, y, w, h)), 0, 0)
  local pixel = draw.px(parent, 1)
  local face = colours.edge and group.add(draw.inside(parent, normal, x, y, w, h), pixel, pixel) or bg
  local t = group.add(draw.text(parent, draw.FONTS.body, ui.AlignMode.CENTRE, x, y, w, h), 0, 0)
  draw.set(t, "content", label)
  draw.set(t, "rgb", colours.dark or colours.text or draw.COLOURS.text)
  draw.set(t, "isShadowed", colours.dark == nil)
  draw.on(bg, "ONMOUSEOVER", function()
    draw.set(face, "rgb", hover)
  end)
  draw.on(bg, "ONMOUSELEAVE", function()
    draw.set(face, "rgb", normal)
  end)
  draw.on(bg, "ONCLICK", function()
    onClick()
  end)
  return { bg = bg, label = t, group = group }
end

-- A gold heading over a group of controls, w wide at x, y on parent.
function controls.heading(parent, words, x, y, w)
  local text = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, y, w, controls.HEAD_H - 2)
  draw.set(text, "content", words)
  draw.set(text, "rgb", draw.WINDOW.accent)
end

-- Three buttons and the space between them are as wide as a column of settings.
local BUTTON_W, BUTTON_GAP = 104, 8

-- A line of buttons at y on parent, { label, press } each, from the last, which ends at right. Returns what
-- controls.button does for each.
function controls.buttonLine(parent, right, y, buttons)
  local made = {}
  for i, button in ipairs(buttons) do
    local x = right - i * BUTTON_W - (i - 1) * BUTTON_GAP
    made[i] = controls.button(parent, button.label, x, y, BUTTON_W, controls.H, "dark", button.press)
  end
  return made
end

-- A w by h text field at x, y taking up to maxLength characters, drawn with the plain input style, or the search
-- box style when search is true.
function controls.inputField(parent, x, y, w, h, maxLength, search)
  local field = draw.new(ui.InputField, parent)
  draw.pos(field, x, y)
  draw.size(field, w, h)
  field:Setup(ui.TextContentVisibilityMode.VISIBLE, ui.InputFieldFilterMode.NONE, maxLength)
  return sizeText(styled(field, search and "INPUT_SEARCHBOX_24PX" or "INPUT_DEFAULT"), "text")
end

-- Edits to the contents of every text field.
local edits = 0

-- Runs fn, when given, with a text field's ONCONTENTCHANGED arguments, and counts the edit, though not a report on
-- Enter, Esc or focus loss. The client also reports what the plugin writes as an edit, which this leaves out, so write
-- a field's content through draw.set. Every inputField needs one, so a key typed into it is not taken for a keybind.
function controls.onEdit(field, fn)
  draw.on(field, "ONCONTENTCHANGED", function(c, reason, contents)
    local typed = draw.observe(field, "content", contents)
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      if not typed then
        return
      end
      edits = edits + 1
    end
    if fn ~= nil then
      fn(c, reason, contents)
    end
  end)
end

-- How many edits the text fields have had, which only grows.
function controls.edits()
  return edits
end

-- Draws a list's open entries on the game's legacy list background, which is solid and framed, where the
-- default one shows what is behind it.
local function solidEntries(list)
  list.entrySprite.sprite = id.Sprite.DROPDOWN_DEFAULT_LIST_BACKGROUND_LEGACY
end

-- A controls.dropdown of choices, { id, label } each, that never change. onPick(id) runs when the player picks another.
-- Returns { list, show(id) }: show picks id, writing only when the list shows another.
function controls.choices(parent, x, y, w, h, choices, onPick)
  local entries = {}
  for i, choice in ipairs(choices) do
    entries[i] = { id = choice.id, name = choice.label }
  end
  -- The id the list shows.
  local shown = NOTHING
  local dropdown = controls.dropdown(parent, x, y, w, h, function(id)
    shown = id
    onPick(id)
  end)
  return {
    list = dropdown.list,
    show = function(id)
      if id ~= shown then
        shown = id
        dropdown.show(entries, id)
      end
    end,
  }
end

-- The game's select list, w by h at x, y on parent: the chosen entry beside a gold down arrow, opening a list under it,
-- which scrolls past 8 entries. onPick(id) runs when the player picks another entry. Returns { list, show(entries,
-- chosen) }: show lists entries, each { id, name }, in order with id chosen picked, a name too long for w cut short.
function controls.dropdown(parent, x, y, w, h, onPick)
  local list = draw.new(ui.List, parent)
  draw.pos(list, x, y)
  draw.size(list, w, h)
  sizeText(styled(list, "DROPDOWN_DEFAULT"), "entryText")
  pcall(sizeEntries, list)
  draw.set(list, "dropdownMaxVisibleEntries", 8)
  -- The stylesheet draws the open list see-through, so it takes the solid background.
  pcall(solidEntries, list)
  -- The client numbers the listed entries from 0 and selects by that number, so each entry's id sits at its
  -- number plus 1. A pick reports the old entry, then the new one as selected.
  local ids = {}
  draw.on(list, "ONSELECTIONCHANGED", function(_, entryID, kind)
    local id = ids[util.whole(entryID) + 1]
    if kind == ui.SelectionChangeEvent.SELECTED and id ~= nil then
      onPick(id)
    end
  end)
  return {
    list = list,
    show = function(entries, chosen)
      local names = {}
      local at = 0
      ids = {}
      for i, entry in ipairs(entries) do
        names[i] = labels.windowCut(entry.name, w - ARROW_W, draw.POINTS.body)
        ids[i] = entry.id
        if entry.id == chosen then
          at = i - 1
        end
      end
      list:SetEntries(names)
      list:SetEntrySelected(at, true)
    end,
  }
end

-- A typed whole number from low to high in steps of step in a w by h field at x, y. A keystroke leaving a number in
-- range on a step calls onChoose(n); Enter, Esc or focus loss calls it with a typed number other than the one shown,
-- rounded to a step and clamped, then shows the chosen value again, so the field never keeps text it did not take.
-- Half typed text goes as another control redraws the page. unit, optional, shows after the number. Returns { field,
-- show(n), limit(low, high), close() }: limit gives another range, and close, for a field about to go, drops late
-- reports.
function controls.numberField(parent, x, y, w, h, low, high, onChoose, step, unit)
  unit = unit or ""
  local field = controls.inputField(parent, x, y, w, h, math.max(#tostring(low), #tostring(high)) + #unit)
  local number = { field = field }
  -- The number last shown, as text.
  local shown = nil
  -- Whether the field holds typing not yet entered.
  local typing = false
  -- The number last typed that was in range, until another is typed or shown, and whether onChoose is running for it.
  local chosen, choosing = nil, false
  -- Whether show dropped what was typed, which the client still reports, as the focus loss comes after the click that
  -- caused it.
  local dropped = false
  local closed = false

  function number.show(n)
    shown = tostring(n) .. unit
    -- Typing goes on from what is in the field.
    if n == chosen then
      return
    end
    chosen = nil
    if typing and not choosing then
      typing, dropped = false, true
    end
    draw.set(field, "content", shown)
  end

  function number.limit(from, to)
    low, high = from, to
  end

  function number.close()
    closed = true
  end

  controls.onEdit(field, function(_, reason, contents)
    if closed then
      return
    end
    local n = math.tointeger(tonumber((contents or ""):match("^%s*(%-?%d+)%s*%%?%s*$")))
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      typing, dropped, chosen = true, false, nil
      if n ~= nil and n >= low and n <= high and n % step == 0 then
        chosen, choosing = n, true
        onChoose(n)
        choosing = false
      end
      return
    end
    typing, chosen = false, nil
    if not dropped and n ~= nil and tostring(n) .. unit ~= shown then
      onChoose(util.whole(clamp((n + step // 2) // step * step, low, high)))
    end
    dropped = false
    if shown ~= nil then
      draw.set(field, "content", shown)
    end
  end)
  return number
end

-- The game's own button, w by h at x, y on parent, reading label. onPress runs on each press. Returns the button.
function controls.gameButton(parent, label, x, y, w, h, onPress)
  local button = sizeText(styled(draw.new(ui.Button, parent), "BUTTON_DEFAULT"), "text")
  draw.pos(button, x, y)
  draw.size(button, w, h)
  draw.set(button, "label", label)
  draw.on(button, "ONBUTTONPRESSED", function()
    onPress()
  end)
  return button
end

-- The game's check box, its frame at x, y on parent. onToggle(ticked) runs when the player ticks or unticks it, with
-- the state the press reports: the box's value can still read its old state inside the hook. Returns { check,
-- show(ticked) }: show ticks it or not, writing only when that changes.
function controls.check(parent, x, y, onToggle)
  local check = styled(draw.new(ui.Check, parent), "CHECKBOX_DEFAULT")
  -- The client draws the frame a pixel inside the component.
  local pixel = draw.px(check, 1)
  draw.pos(check, x - pixel, y - pixel)
  draw.size(check, controls.CHECK + 2 * pixel, controls.CHECK + 2 * pixel)
  local shown = false
  draw.on(check, "ONBUTTONPRESSED", function(_, now)
    local ticked = now == 1 or now == true
    if ticked == shown then
      return
    end
    shown = ticked
    onToggle(ticked)
  end)
  return {
    check = check,
    show = function(ticked)
      -- The player's ticks change value outside src/ui/draw, so this writes it directly.
      if ticked ~= shown then
        shown = ticked
        check.value = ticked
      end
    end,
  }
end

controls.TICK_ROW_H = 26

-- A row w wide at y down parent, which its rows fill from the top, shaded by turns: label at its left and a check box
-- at its right. onToggle(ticked) runs as the player ticks it. Returns the controls.check.
function controls.tickRow(parent, label, y, w, onToggle)
  local rowH, pad = controls.TICK_ROW_H, controls.ROW_PAD
  draw.rect(parent, (y // rowH) % 2 == 0 and draw.WINDOW.row or draw.WINDOW.rowAlt, 0, y, w, rowH)
  local x = w - controls.CHECK
  local title = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, pad, y, x - 2 * pad, rowH)
  draw.set(title, "content", label)
  return controls.check(parent, x, y + (rowH - controls.CHECK) // 2, onToggle)
end

-- The width of a controls.stepper's buttons.
local STEP_W = 24
-- Alpha of a control whose setting has no effect at the moment.
controls.FADED = 0.45

-- A "- number +" stepper at x, y on parent, of the size every control has: a numberField between two game buttons that
-- move the number by step from low to high. save(n) takes each new one. Returns { show(n), fade(faded), limit(low,
-- high), close() }: show puts n in the field, fade dims it all while its setting has no effect, and limit and close are
-- the numberField's. fontOf(n), optional, is the font the client has for text of size n. Several sizes share one, so
-- the buttons skip to the next size that looks different, and one with none left is dimmed.
function controls.stepper(parent, x, y, low, high, step, save, fontOf)
  local w, h, inset = controls.W, controls.H, STEP_W + controls.GAP
  local field = controls.numberField(parent, x + inset, y, w - 2 * inset, h, low, high, save, step)
  local shown, dimmed = low, false
  -- The number a button that steps by delta moves to, the one shown when it has none.
  local function toward(delta)
    local to = util.whole(clamp(shown + delta, low, high))
    while fontOf ~= nil and fontOf(to) == fontOf(shown) do
      if to + delta < low or to + delta > high then
        return shown
      end
      to = to + delta
    end
    return to
  end
  local function move(delta)
    return function()
      local to = toward(delta)
      if fontOf == nil or to ~= shown then
        save(to)
      end
    end
  end
  local minus = controls.gameButton(parent, "-", x, y, STEP_W, h, move(-step))
  local plus = controls.gameButton(parent, "+", x + w - STEP_W, y, STEP_W, h, move(step))
  local function fadeEnds()
    for button, delta in pairs({ [minus] = -step, [plus] = step }) do
      local stuck = fontOf ~= nil and toward(delta) == shown
      draw.set(button, "alpha", (dimmed or stuck) and controls.FADED or 1)
    end
    draw.set(field.field, "alpha", dimmed and controls.FADED or 1)
  end
  return {
    close = field.close,
    limit = function(from, to)
      low, high = from, to
      field.limit(from, to)
    end,
    show = function(n)
      shown = n
      field.show(n)
      fadeEnds()
    end,
    fade = function(faded)
      dimmed = faded
      fadeEnds()
    end,
  }
end

-- A group of options window choice buttons, such as a row of choices, that draws every button's frame on one
-- canvas on parent. controls.option adds a button to it; a hover or a change of choice redraws the canvas.
function controls.optionGroup(parent)
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, 0, 0)
  return { canvas = canvas, options = {}, w = 0, h = 0 }
end

-- Adds o's frame to canvas: its edge, then its face 1px inside.
local function addFrame(canvas, o)
  local W = draw.WINDOW
  local edge, face = o.chosen and W.accent or W.bronze, o.chosen and W.pick or o.hovered and W.buttonHover or W.button
  paint.box(canvas, o.x, o.y, o.w, o.h, draw.opaque(edge), draw.opaque(face))
end

local function redrawFrames(group)
  group.canvas:Clear()
  for _, o in ipairs(group.options) do
    addFrame(group.canvas, o)
  end
end

-- An options window choice button at x, y sized w by h: dark with a bronze edge and lighter while hovered, or once
-- controls.showOption marks it chosen, dark gold with a gold edge. Its frame draws on group, a controls.optionGroup, or
-- on a group of its own. onClick() runs on a click. Returns { bg, label, canvas }: bg is the transparent hit area,
-- which onClick and hover hang from, and canvas the group's.
function controls.option(parent, label, x, y, w, h, onClick, group)
  group = group or controls.optionGroup(parent)
  local o = { x = x, y = y, w = w, h = h, chosen = false, hovered = false, canvas = group.canvas }
  group.options[#group.options + 1] = o
  group.w = math.max(group.w, x + w)
  group.h = math.max(group.h, y + h)
  draw.size(group.canvas, group.w, group.h)
  addFrame(group.canvas, o)
  o.bg = draw.hitArea(draw.rect(parent, draw.WINDOW.bronze, x, y, w, h))
  draw.set(o.bg, "alpha", 0)
  o.label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.CENTRE, x, y, w, h)
  draw.set(o.label, "content", label)
  draw.on(o.bg, "ONMOUSEOVER", function()
    if not o.chosen and not o.hovered then
      o.hovered = true
      redrawFrames(group)
    end
  end)
  draw.on(o.bg, "ONMOUSELEAVE", function()
    if o.hovered then
      o.hovered = false
      redrawFrames(group)
    end
  end)
  draw.on(o.bg, "ONCLICK", function()
    onClick()
  end)
  o.group = group
  return o
end

-- Paints a row dark gold in a gold edge while chosen, and in the colour plain otherwise, with an edge of line when
-- given. edge is a rectangle of the row's whole box, under face, a draw.inside of it.
function controls.paintChosen(edge, face, chosen, plain, line)
  draw.set(edge, "rgb", chosen and draw.WINDOW.accent or line or plain)
  draw.set(face, "rgb", chosen and draw.WINDOW.pick or plain)
end

-- The side of a radio button, how far it and the name beside it are from the start of their row, and the game's sprites
-- for one that is on and one that is off.
local RADIO, RADIO_X = 16, 13
controls.RADIO_NAME_X = 42
local ON, OFF = id.Sprite.RS3_BTN_RADIO_ON, id.Sprite.RS3_BTN_RADIO_OFF

-- One of a few choices as a row w by h at x, y: a radio button, and label in the top labelH of it. onPick runs on a
-- click anywhere on it. Returns show(chosen).
function controls.radioRow(parent, label, x, y, w, h, labelH, onPick)
  local W = draw.WINDOW
  local edge, face = draw.rect(parent, W.line, x, y, w, h), draw.inside(parent, W.row, x, y, w, h)
  local dot = draw.new(ui.Sprite, parent)
  draw.pos(dot, x + RADIO_X, y + (h - RADIO) // 2)
  draw.size(dot, RADIO, RADIO)
  local nameX = controls.RADIO_NAME_X
  local name = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x + nameX, y, w - nameX, labelH)
  draw.set(name, "content", label)
  draw.on(draw.hitArea(edge), "ONCLICK", onPick)
  return function(chosen)
    controls.paintChosen(edge, face, chosen, W.row, W.line)
    draw.set(dot, "sprite", chosen and ON or OFF)
  end
end

-- Marks a controls.option chosen or not, redrawing its group's frames when that changes.
function controls.showOption(o, chosen)
  if o.chosen ~= chosen then
    o.chosen = chosen
    o.hovered = false
    redrawFrames(o.group)
  end
end

-- The game's window close X: its normal and hovered sprites and its size.
local CLOSE =
  { normal = id.Sprite.RS3_BTN_MODAL_WINDOW_1_CLOSE_NML, hover = id.Sprite.RS3_BTN_MODAL_WINDOW_1_CLOSE_OVR }
controls.CLOSE_SIZE = 20

-- A close X at x, y on parent, lit while hovered, calling onClick when clicked. A click unlights it, since its
-- popup hides with the cursor still over it. Returns the sprite.
function controls.closeButton(parent, x, y, onClick)
  local button = draw.hitArea(draw.new(ui.Sprite, parent))
  draw.pos(button, x, y)
  draw.size(button, controls.CLOSE_SIZE, controls.CLOSE_SIZE)
  draw.set(button, "sprite", CLOSE.normal)
  draw.on(button, "ONMOUSEOVER", function()
    draw.set(button, "sprite", CLOSE.hover)
  end)
  draw.on(button, "ONMOUSELEAVE", function()
    draw.set(button, "sprite", CLOSE.normal)
  end)
  draw.on(button, "ONCLICK", function()
    draw.set(button, "sprite", CLOSE.normal)
    onClick()
  end)
  return button
end

return controls
