-- Controls for the options window and edit mode, built on src/ui/draw: buttons, text and number fields, steppers,
-- choice buttons and the close X, and the game's own button, radio group, check box and select list, which cost
-- one component each.
local draw = require("src/ui/draw")
local util = require("src/lib/util")

local styled = draw.styled

local controls = {}

-- Button fills: normal and hover colours, dark text for the bright ones, and an edge colour for the edged ones.
-- plain, edged and accent suit edit mode; dark suits the options window.
local FILLS = {
  plain = { draw.COLOURS.button, draw.COLOURS.buttonHover },
  edged = { draw.COLOURS.button, draw.COLOURS.buttonHover, edge = draw.COLOURS.spotEdge },
  accent = { draw.COLOURS.accent, draw.COLOURS.accentHover, dark = draw.COLOURS.accentText },
  dark = { draw.WINDOW.button, draw.WINDOW.buttonHover, edge = draw.WINDOW.bronze, text = draw.WINDOW.text },
}

local STAGE_FILL = 0x3c4a40

-- A flat button with a centred label that lightens on hover. fill names a FILLS entry, plain when nil. An edged
-- fill draws a 1px edge inside the button's box. onClick takes the click's x and y inside the button. Returns
-- { bg, label, group }: bg is the hit area, and group, a draw.group of every part, moves and hides the button.
function controls.button(parent, label, x, y, w, h, fill, onClick)
  local colours = FILLS[fill or "plain"]
  local normal = colours[1]
  local hover = colours[2]
  local group = draw.group()
  local bg = group.add(draw.hitArea(draw.rect(parent, colours.edge or normal, x, y, w, h)), 0, 0)
  local face = colours.edge and group.add(draw.rect(parent, normal, x + 1, y + 1, w - 2, h - 2), 1, 1) or bg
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
  draw.on(bg, "ONCLICK", function(_, cx, cy)
    onClick(cx, cy)
  end)
  return { bg = bg, label = t, group = group }
end

-- Puts back the label of the button waiting for its second click, or nil while none is.
local putBack = nil

-- Forgets the first click on an askButton. Run as the player leaves the page, tab or entry it acts on.
function controls.forgetAsk()
  if putBack ~= nil then
    putBack()
    putBack = nil
  end
end

-- A dark button that acts on a second click: the first changes its label to asking, until controls.forgetAsk or a
-- click on another. lands(cy), when given, says whether a click cy down it counts. Returns the controls.button.
function controls.askButton(parent, label, asking, x, y, w, h, onClick, lands)
  local button
  local function reset()
    draw.set(button.label, "content", label)
  end
  button = controls.button(parent, label, x, y, w, h, "dark", function(_, cy)
    if lands ~= nil and not lands(cy) then
      return
    end
    local asked = putBack == reset
    controls.forgetAsk()
    if asked then
      onClick()
    else
      putBack = reset
      draw.set(button.label, "content", asking)
    end
  end)
  return button
end

-- The framed strip a page previews on, w by h at x, y on parent. Returns the layer inside its frame, whose size is 2
-- less each way.
function controls.stage(parent, x, y, w, h)
  draw.rect(parent, draw.WINDOW.line, x, y, w, h)
  local stage = draw.new(ui.Layer, parent)
  draw.pos(stage, x + 1, y + 1)
  draw.size(stage, w - 2, h - 2)
  draw.rect(stage, STAGE_FILL, 0, 0, w - 2, h - 2)
  return stage
end

-- A w by h text field at x, y taking up to maxLength characters, drawn with the plain input style, or the search
-- box style when search is true.
function controls.inputField(parent, x, y, w, h, maxLength, search)
  local field = draw.new(ui.InputField, parent)
  draw.pos(field, x, y)
  draw.size(field, w, h)
  field:Setup(ui.TextContentVisibilityMode.VISIBLE, ui.InputFieldFilterMode.NONE, maxLength)
  return styled(field, search and "INPUT_SEARCHBOX_24PX" or "INPUT_DEFAULT")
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
-- Returns { list, show(id), fade(faded) }: show picks id, writing only when it is another, and fade dims it while its
-- setting has no effect.
function controls.choices(parent, x, y, w, h, choices, onPick)
  local dropdown = controls.dropdown(parent, x, y, w, h, onPick)
  local entries = {}
  for i, choice in ipairs(choices) do
    entries[i] = { id = choice.id, name = choice.label }
  end
  local shown = nil
  return {
    list = dropdown.list,
    show = function(id)
      if id ~= shown then
        shown = id
        dropdown.show(entries, id)
      end
    end,
    fade = function(faded)
      draw.set(dropdown.list, "alpha", faded and controls.FADED or 1)
    end,
  }
end

-- The game's select list, w by h at x, y on parent: the chosen entry beside a gold down arrow, opening a list under it,
-- which scrolls past 8 entries. onPick(id) runs when the player picks another entry. Returns { list, show(entries,
-- chosen) }: show lists entries, each { id, name }, in order with id chosen picked.
function controls.dropdown(parent, x, y, w, h, onPick)
  local list = draw.new(ui.List, parent)
  draw.pos(list, x, y)
  draw.size(list, w, h)
  styled(list, "DROPDOWN_DEFAULT")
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
        names[i] = entry.name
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
-- Half typed text goes as another control redraws the page.
-- Returns { field, show(n, text), clip(clipped), limit(low, high), close() }: show reads text in place of n, clip
-- blanks the field while clipped, limit gives another range, and close, for a field about to go, drops late reports.
function controls.numberField(parent, x, y, w, h, low, high, onChoose, step)
  local field = controls.inputField(parent, x, y, w, h, math.max(#tostring(low), #tostring(high)))
  local number = { field = field }
  local shown
  local clipped, closed = false, false
  -- Whether the field holds typing not yet entered, a number it reported is being saved, and its next report is of
  -- typing it has dropped, as the client reports the focus loss after the click that caused it.
  local typing, choosing, dropped = false, false, false

  local function showText()
    draw.set(field, "content", clipped and "" or shown)
  end

  function number.show(n, text)
    shown = text or tostring(n)
    if typing and not choosing then
      typing, dropped = false, true
    end
    showText()
  end

  function number.clip(c)
    if c ~= clipped then
      clipped = c
      if shown ~= nil then
        showText()
      end
    end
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
    local n = math.tointeger(tonumber((contents or ""):match("^%s*(%-?%d+)%s*$")))
    if reason == ui.InputFieldActionResult.CONTENT_CHANGE then
      typing, dropped = true, false
      if n ~= nil and n >= low and n <= high and n % step == 0 then
        choosing = true
        onChoose(n)
        choosing = false
      end
      return
    end
    typing = false
    if not dropped and n ~= nil and tostring(n) ~= shown then
      onChoose(util.whole(clamp((n + step // 2) // step * step, low, high)))
    end
    dropped = false
    if shown ~= nil then
      showText()
    end
  end)
  return number
end

-- The game's own button, w by h at x, y on parent, reading label. onPress runs on each press. Returns the button.
function controls.gameButton(parent, label, x, y, w, h, onPress)
  local button = styled(draw.new(ui.Button, parent), "BUTTON_DEFAULT")
  draw.pos(button, x, y)
  draw.size(button, w, h)
  draw.set(button, "label", label)
  draw.on(button, "ONBUTTONPRESSED", function()
    onPress()
  end)
  return button
end

-- The game's radio group, w by h at x, y on parent: a round button left of each choice's label, { id, label },
-- in columns columns, one choice at a time. onChoose(id) runs on the player's choice. Returns { group,
-- show(id) }: show marks id chosen, or none when no choice has it, writing only when that changes.
function controls.radio(parent, x, y, w, h, choices, columns, onChoose)
  local group = styled(draw.new(ui.RadioGroup, parent), "RADIO_DEFAULT")
  draw.pos(group, x, y)
  draw.size(group, w, h)
  group:SetVisualParams(columns, 4, 16, 6)
  local entryOf = {}
  for i, choice in ipairs(choices) do
    group:Add(i, choice.label)
    entryOf[choice.id] = i
  end
  local shownEntry = nil
  draw.on(group, "ONSELECTIONCHANGED", function(_, entry, selected)
    if selected ~= 1 or entry == shownEntry or choices[entry] == nil then
      return
    end
    shownEntry = entry
    onChoose(choices[entry].id)
  end)
  return {
    group = group,
    -- With one choice at a time the client refuses to clear or move the choice itself, so the limits open
    -- while it moves.
    show = function(value)
      local entry = entryOf[value]
      if entry == shownEntry then
        return
      end
      group:SetSelectionLimits(0, 1)
      if shownEntry ~= nil then
        group:SetOptionSelected(shownEntry, false, false)
      end
      if entry ~= nil then
        group:SetOptionSelected(entry, true, false)
        group:SetSelectionLimits(1, 1)
      end
      shownEntry = entry
    end,
  }
end

-- The game's check box, size by size at x, y on parent. onToggle(ticked) runs when the player ticks or unticks
-- it, with the state the press reports: the box's value can still read its old state inside the hook. Returns
-- { check, show(ticked), fade(faded) }: show ticks it or not, writing only when that changes, and fade dims it
-- while its setting has no effect.
function controls.check(parent, x, y, size, onToggle)
  local check = styled(draw.new(ui.Check, parent), "CHECKBOX_DEFAULT")
  draw.pos(check, x, y)
  draw.size(check, size, size)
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
    fade = function(faded)
      draw.set(check, "alpha", faded and controls.FADED or 1)
    end,
  }
end

-- The height of a controls.tickRow, its tick box's side and the inset of its name and tick.
controls.TICK_ROW_H = 26
local TICK_SIDE = 17
local TICK_PAD = 10

-- A row w wide at y down parent, which its rows fill from the top, shaded by turns: label at its left and a check box
-- at its right. onToggle(ticked) runs as the player ticks it. Returns the controls.check.
function controls.tickRow(parent, label, y, w, onToggle)
  local rowH = controls.TICK_ROW_H
  draw.rect(parent, (y // rowH) % 2 == 0 and draw.WINDOW.row or draw.WINDOW.rowAlt, 0, y, w, rowH)
  local labelW = w - 2 * TICK_PAD - TICK_SIDE
  local title = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, TICK_PAD, y, labelW, rowH)
  draw.set(title, "content", label)
  return controls.check(parent, w - TICK_PAD - TICK_SIDE, y + (rowH - TICK_SIDE) // 2, TICK_SIDE, onToggle)
end

-- The width of a controls.stepper, and the height of its buttons.
controls.STEPPER_W = 124
local STEPPER_H = 28
local STEPPER_FIELD_H = 24
-- Alpha of a control whose setting has no effect at the moment.
controls.FADED = 0.45

-- A "- number +" stepper at x, y on parent, w wide, controls.STEPPER_W when nil: a numberField between two game
-- buttons that move the number by step from low to high. save(n) takes each new one. Returns { show(n, text),
-- fade(faded), clip(clipped), limit(low, high), close(), field, fieldY, fieldH, buttons }: show puts n, or text when
-- given, in the field, fade dims it all while its setting has no effect, clip, limit and close are the numberField's,
-- and fieldY is the field's top on parent. drawn(n), optional, says what n draws as: the buttons pass over the numbers
-- that draw as the one shown does, and one with no other left its way is dimmed and does nothing.
function controls.stepper(parent, x, y, low, high, step, save, w, drawn)
  w = w or controls.STEPPER_W
  local field = controls.numberField(parent, x + 32, y + 2, w - 68, STEPPER_FIELD_H, low, high, save, step)
  local shown, dimmed = low, false
  -- The number a button that steps by delta moves to, the one shown when it has none.
  local function toward(delta)
    local to = util.whole(clamp(shown + delta, low, high))
    while drawn ~= nil and drawn(to) == drawn(shown) do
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
      if drawn == nil or to ~= shown then
        save(to)
      end
    end
  end
  local minus = controls.gameButton(parent, "-", x, y, STEPPER_H, STEPPER_H, move(-step))
  local plus = controls.gameButton(parent, "+", x + w - STEPPER_H, y, STEPPER_H, STEPPER_H, move(step))
  local function paint()
    for button, delta in pairs({ [minus] = -step, [plus] = step }) do
      local stuck = drawn ~= nil and toward(delta) == shown
      draw.set(button, "alpha", (dimmed or stuck) and controls.FADED or 1)
    end
    draw.set(field.field, "alpha", dimmed and controls.FADED or 1)
  end
  return {
    field = field.field,
    clip = field.clip,
    close = field.close,
    limit = function(from, to)
      low, high = from, to
      field.limit(from, to)
    end,
    fieldY = y + 2,
    fieldH = STEPPER_FIELD_H,
    buttons = { minus, plus },
    show = function(n, text)
      shown = n
      field.show(n, text)
      paint()
    end,
    fade = function(faded)
      dimmed = faded
      paint()
    end,
  }
end

-- The side of a controls.places picker's cell, the gap between two, and the side of the whole picker.
local PLACE_CELL = 10
local PLACE_GAP = 2
controls.PLACES_W = 3 * PLACE_CELL + 2 * PLACE_GAP
-- The cell that stands for the icon while the places round it are picked.
local ICON_FACE = 0x8f8674

-- A picker of nine places on an element at x, y on parent, controls.PLACES_W square, or smaller with cells cell
-- pixels wide: three rows of three cells on one canvas, hollow but for the chosen one, dark gold with a gold edge and
-- dot. onPick(place) takes the place clicked, 1 to 9 across then down from the top left. Returns { show(place, still,
-- outside), hit }: show hides the picker for nil, and with still shows a place that cannot be picked, filled plain.
-- With outside the middle stands for the icon, stone and never picked, and the rest for the places round it. hit is the
-- area that takes the click.
function controls.places(parent, x, y, onPick, cell)
  cell = cell or PLACE_CELL
  local W, step = draw.WINDOW, cell + PLACE_GAP
  local side = 3 * step - PLACE_GAP
  local canvas = draw.new(ui.Canvas, parent)
  draw.pos(canvas, x, y)
  draw.size(canvas, side, side)
  local hit = draw.hitArea(draw.rect(parent, W.bronze, x, y, side, side))
  draw.set(hit, "alpha", 0)
  local shown, stillShown, outsideShown = nil, nil, nil
  draw.on(hit, "ONCLICK", function(_, cx, cy)
    local column = math.floor(clamp(cx // step, 0, 2))
    local row = math.floor(clamp(cy // step, 0, 2))
    local place = row * 3 + column + 1
    if place ~= 5 or not outsideShown then
      onPick(place)
    end
  end)
  return {
    hit = hit,
    show = function(place, still, outside)
      draw.set(canvas, "hidden", place == nil)
      draw.set(hit, "hidden", place == nil or still == true)
      if place == nil or place == shown and still == stillShown and outside == outsideShown then
        return
      end
      shown, stillShown, outsideShown = place, still, outside
      local edge = still and W.mutedText or W.accent
      canvas:Clear()
      for i = 1, 9 do
        local cx, cy = (i - 1) % 3 * step, (i - 1) // 3 * step
        local icon = outside and i == 5
        local function square(inset, rgb)
          canvas:AddRectangle(cx + inset, cy + inset, cell - 2 * inset, cell - 2 * inset, draw.opaque(rgb))
        end
        square(0, i == place and edge or icon and ICON_FACE or W.bronze)
        if i ~= place and not icon then
          square(1, W.border)
        elseif i == place and not still then
          square(1, W.pick)
          square(3, W.accent)
        end
      end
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
  canvas:AddRectangle(o.x, o.y, o.w, o.h, draw.opaque(o.chosen and W.accent or W.bronze))
  local face = o.chosen and W.pick or o.hovered and W.buttonHover or W.button
  canvas:AddRectangle(o.x + 1, o.y + 1, o.w - 2, o.h - 2, draw.opaque(face))
end

local function redrawFrames(group)
  group.canvas:Clear()
  for _, o in ipairs(group.options) do
    addFrame(group.canvas, o)
  end
end

-- An options window choice button at x, y sized w by h: dark with a bronze edge and lighter while hovered, or once
-- controls.showOption marks it chosen, dark gold with a gold edge. Its frame draws on group, a controls.optionGroup, or
-- on a group of its own. onClick takes the click's x and y inside the button. Returns { bg, label, canvas }: bg is the
-- transparent hit area, which onClick and hover hang from, and canvas the group's.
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
  draw.on(o.bg, "ONCLICK", function(_, cx, cy)
    onClick(cx, cy)
  end)
  o.group = group
  return o
end

-- Paints a row dark gold in a gold edge while chosen, and in the colour plain otherwise, with an edge of line when
-- given. edge is a rectangle of the row's whole box, under face, one 1px smaller on each side.
function controls.paintChosen(edge, face, chosen, plain, line)
  draw.set(edge, "rgb", chosen and draw.WINDOW.accent or line or plain)
  draw.set(face, "rgb", chosen and draw.WINDOW.pick or plain)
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
