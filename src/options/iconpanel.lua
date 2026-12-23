-- The settings of the icon chosen on the Cooldown manager's Abilities tab: its picture, zoom and colours, its name,
-- and for each of its labels whether it shows as its bar's do, by settings of its own, or not at all. A change shows
-- on every bar with the icon. An icon that shows one of two abilities by the hands wielded has settings for each.
local controls = require("src/ui/controls")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local iconpicker = require("src/options/iconpicker")
local labels = require("src/settings/labels")
local labeltable = require("src/options/labeltable")
local presets = require("src/data/presets")
local savedgroups = require("src/settings/savedgroups")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local util = require("src/lib/util")
local zoomicon = require("src/elements/zoomicon")

local iconpanel = {}

local set = draw.set
local text = draw.windowText
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW
local LEFT, CENTRE = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE

local BUTTON_H = 28
local FIELD_H = 24
-- The header's height, and the space to the settings under it.
local HEAD_H = 34
-- The width of the ability's name, and what surely fits one of its characters.
local TITLE_W, NAME_CHAR_W = 236, 8
-- The picture's side, and the left column's width, the step between its rows and the width of a row's name.
local PICTURE = 56
local LEFT_W = 190
local LEFT_ROW = 34
local LABEL_W = 90
-- The labels' table: its left from the panel's, its heading's height, its rows' height and its columns' lefts.
local TABLE_X = 202
local TABLE_HEAD = 18
local ROW_H = 36
local SHOWS_X, SHOWS_W = 139, 108
local PLACE_X, PLACE_CELL = 250, 8
local SIDE_X, SIDE_W = 282, 56
local ALIGN_X, ALIGN_W = 342, 28
local X_X, Y_X, NUDGE_W = 372, 405, 30
local SIZE_X, SIZE_W = 438, 32
local COLOUR_X = 474
-- The place picker's side.
local PLACES_W = 3 * PLACE_CELL + 4
-- The height of a label's Inside and align buttons.
local SMALL_H = 26
-- The align button's picture: the width of each of its three lines, 2 px tall and 4 apart.
local LINES, LINES_W = { 14, 8, 11 }, 14
iconpanel.H = HEAD_H + TABLE_HEAD + 6 * ROW_H

-- What an icon's background or border can be: its bar's, a named colour or a picked one.
local BAR_COLOUR = { id = "bar", label = "Same as bar" }
local TILE_COLOURS = { BAR_COLOUR, { id = "white", label = "White", rgb = 0xffffff }, table.unpack(style.COLOURS) }
-- How a label can show, by whether the icon has settings of its own for it.
local SHOWS = { { id = "bar", label = "Same as bar" }, { id = "own", label = "Own" }, { id = "off", label = "Off" } }
-- The labels in the order listed. An item's name has a label of its own, which takes the Name row for an item.
local ROWS = {
  { id = "keybind", label = "Keybind" },
  { id = "seconds", label = "Cooldown" },
  { id = "buff", label = "Buff time" },
  { id = "count", label = "Charges and stacks" },
  { id = "name", label = "Name" },
}

local function say(parent, content, font, align, x, y, w, h, rgb)
  local t = text(parent, font, align, x, y, w, h)
  set(t, "content", content)
  if rgb ~= nil then
    set(t, "rgb", rgb)
  end
  return t
end

-- What the panel's parts read and save of the icon chosen on bar, src/options/cooldownpage's chosen bar. Returns {
-- key, model, art, save, id, label, saveLabel, showLabel }.
local function editing(bar)
  local saved = bar.saved
  local e = {}

  -- The key of the ability whose settings show.
  function e.key()
    return bar.shown(bar.chosen())
  end

  function e.model()
    return bar.tiles({ bar.chosen() })[1]
  end

  -- Its src/settings/tileicon record, or nil.
  function e.art()
    return saved.tileIcon(e.key())
  end

  -- Saves one field of the record, or with unsaved only shows it.
  function e.save(field, value, unsaved)
    if saved.setTileIcon(e.key(), field, value, unsaved) then
      bar.changed()
    end
  end

  -- The id of the label row changes.
  function e.id(row)
    return row.id == "name" and e.model().item and "itemName" or row.id
  end

  -- The settings label id shows by, and whether they are the icon's own.
  function e.label(id)
    local art = e.art()
    local own = art and art.labels and art.labels[id]
    return own or bar.group().labels[id], own ~= nil
  end

  -- Gives the icon settings of its own for label id, those it shows by with field set to value.
  function e.saveLabel(id, field, value, unsaved)
    local setting = {}
    for name, held in pairs((e.label(id))) do
      setting[name] = held
    end
    setting[field] = value
    bar.state.sampled = id
    if saved.setTileLabel(e.key(), id, setting, unsaved) then
      bar.changed()
    end
  end

  -- Shows label id as shows, a SHOWS id, says.
  function e.showLabel(id, shows)
    if shows ~= "bar" then
      e.saveLabel(id, "on", shows == "own")
    elseif saved.setTileLabel(e.key(), id, nil) then
      bar.changed()
    end
  end

  return e
end

-- The colour popup's setting for field, "background" or "border", of the icon e is changing on bar.
local function tileColour(bar, e, field)
  local function rgbOf(value)
    local choice = style.find(TILE_COLOURS, value)
    return choice == nil and value or choice.rgb or savedgroups.tileRgb(bar.group(), bar.saved.tileColours(), field)
  end
  return {
    choices = TILE_COLOURS,
    get = function()
      local art = e.art()
      local rgb = art and art[field]
      for _, choice in ipairs(TILE_COLOURS) do
        if choice.rgb == rgb then
          return choice.id
        end
      end
      return rgb
    end,
    rgbOf = rgbOf,
    set = function(value, unsaved)
      e.save(field, value ~= BAR_COLOUR.id and rgbOf(value) or nil, unsaved)
    end,
  }
end

-- The page's colour popup for a form.swatch on a layer down pixels down the page, which opens with its right edge at
-- right, over the labels' table, so the icon and the preview stay in view.
local function tablePopup(bar, right, down)
  return {
    shows = bar.popup.shows,
    openBeside = function(_, top, bottom, setting)
      bar.closePopups()
      bar.popup.openBeside(right, down + top, down + bottom, setting)
    end,
  }
end

-- The left column at x, y on layer: the picture, the button that opens the icon search, which runs choose(), and the
-- icon's zoom, place and colours, picked in popup. Returns its redraw.
local function lookColumn(layer, x, y, bar, e, popup, choose)
  local edge = draw.rect(layer, COLOURS.border, x, y, PICTURE, PICTURE)
  local back = draw.rect(layer, COLOURS.border, x + 1, y + 1, PICTURE - 2, PICTURE - 2)
  local clip, sprite = zoomicon.create(layer)
  draw.pos(clip, x + 1, y + 1)
  draw.size(clip, PICTURE - 2, PICTURE - 2)
  local lock = draw.padlock(layer, x, y, PICTURE)
  local initials = text(layer, FONTS.body, CENTRE, x, y, PICTURE, PICTURE)
  controls.button(layer, "Choose icon", x + LEFT_W - 112, y, 112, BUTTON_H, "dark", choose)

  local rowY = y + PICTURE + 8
  local function label(content)
    say(layer, content, FONTS.body, LEFT, x, rowY, LABEL_W, BUTTON_H)
  end
  local function save(field)
    return function(value)
      e.save(field, value)
    end
  end
  label("Zoom %")
  local zoomW, limits = 116, tileicon.ZOOM
  local zoom =
    controls.stepper(layer, x + LEFT_W - zoomW, rowY, limits.min, limits.max, limits.step, save("zoom"), zoomW)
  rowY = rowY + LEFT_ROW
  label("Move %")
  local nudges = {}
  for i, field in ipairs({ "x", "y" }) do
    local fieldX, limit = x + LEFT_W - 122 + (i - 1) * 64, tileicon.NUDGE
    say(layer, field:upper(), FONTS.body, LEFT, fieldX, rowY, 14, BUTTON_H)
    nudges[field] =
      controls.numberField(layer, fieldX + 16, rowY + 2, 42, FIELD_H, limit.min, limit.max, save(field), 1)
  end
  local colours = {}
  for i, field in ipairs({ "background", "border" }) do
    rowY = rowY + LEFT_ROW
    label(field == "border" and "Border" or "Background")
    local swatch = form.swatch(layer, x + 94, rowY + 1, popup, tileColour(bar, e, field), true)
    local from = text(layer, FONTS.body, LEFT, x + 94 + form.SWATCH + 8, rowY, LEFT_W - 94 - form.SWATCH - 8, BUTTON_H)
    colours[i] = { field = field, swatch = swatch, from = from }
  end

  return function()
    local picture, art = bar.picture(e.model())
    set(edge, "rgb", picture.border)
    set(back, "rgb", picture.background)
    draw.iconOrInitials(sprite, initials, picture)
    zoomicon.place(sprite, PICTURE - 2, art)
    local locked = bar.missing(e.key()) ~= nil
    set(sprite, "alpha", locked and draw.LOCKED_ALPHA or 1)
    set(lock, "hidden", not locked)
    zoom.show(art and art.zoom or 100)
    for field, nudge in pairs(nudges) do
      nudge.show(art and art[field] or 0)
    end
    for _, colour in ipairs(colours) do
      colour.swatch.show()
      set(colour.from, "content", art and art[colour.field] and "Own" or "Bar")
    end
  end
end

-- Three lines of text in the middle of an align button's box at x, y on layer, lined up as a label is with its icon.
-- Returns { canvas, show(at, rgb) }: at is the align's index in labels.ALIGNS.
local function alignLines(layer, x, y)
  local canvas = draw.new(ui.Canvas, layer)
  draw.pos(canvas, x + (ALIGN_W - LINES_W) // 2, y + (SMALL_H - 10) // 2)
  draw.size(canvas, LINES_W, 10)
  local shownAt, shownRgb = nil, nil
  return {
    canvas = canvas,
    show = function(at, rgb)
      if at == shownAt and rgb == shownRgb then
        return
      end
      shownAt, shownRgb = at, rgb
      canvas:Clear()
      for i, w in ipairs(LINES) do
        canvas:AddRectangle((LINES_W - w) * (at - 1) // 2, (i - 1) * 4, w, 2, draw.opaque(rgb))
      end
    end,
  }
end

local function alignIndex(align)
  for i, choice in ipairs(labels.ALIGNS) do
    if choice.id == align then
      return i
    end
  end
end

-- A button at x, y on layer showing how a label lines up with its icon. onPick(align) takes the next align as it is
-- clicked. Returns show(align, applies), which leaves only faint lines while align moves nothing.
local function alignButton(layer, x, y, onPick)
  local at = 1
  local button = controls.option(layer, "", x, y, ALIGN_W, SMALL_H, function()
    onPick(labels.ALIGNS[at % #labels.ALIGNS + 1].id)
  end)
  local lines = alignLines(layer, x, y)
  return function(align, applies)
    at = alignIndex(align)
    draw.hideAll({ button.canvas, button.bg }, not applies)
    lines.show(at, applies and COLOURS.text or COLOURS.bronze)
  end
end

-- The table's row for the label row at x, y on layer, w wide, but for its list. Returns its redraw.
local function labelRow(layer, x, y, w, i, row, bar, e)
  draw.rect(layer, i % 2 == 1 and COLOURS.row or COLOURS.rowAlt, x, y, w, ROW_H)
  say(layer, row.label, FONTS.body, LEFT, x + 6, y, SHOWS_X - 8, ROW_H)
  -- A value typed as the label goes back to its bar's gives it no settings again.
  local function save(field)
    return function(value, unsaved)
      local id = e.id(row)
      if select(2, e.label(id)) then
        e.saveLabel(id, field, value, unsaved)
      end
    end
  end
  local places = controls.places(layer, x + PLACE_X, y + (ROW_H - PLACES_W) // 2, save("place"), PLACE_CELL)

  -- The values an icon's own label takes, and its bar's in their place while it follows the bar.
  local own, barred = draw.new(ui.Layer, layer), draw.new(ui.Layer, layer)
  for _, part in ipairs({ own, barred }) do
    draw.pos(part, x + SIDE_X - 2, y)
    draw.size(part, w - SIDE_X + 2, ROW_H)
  end
  -- Each column's x in those two.
  local function inRow(columnX)
    return columnX - SIDE_X + 2
  end
  local buttonY = (ROW_H - SMALL_H) // 2
  local side = controls.option(own, "", inRow(SIDE_X), buttonY, SIDE_W, SMALL_H, function()
    save("outside")(not e.label(e.id(row)).outside)
  end)
  set(side.label, "font", FONTS.small)
  local showAlign = alignButton(own, inRow(ALIGN_X), buttonY, save("align"))
  local barredSide = text(barred, FONTS.small, CENTRE, inRow(SIDE_X), 0, SIDE_W, ROW_H)
  set(barredSide, "rgb", COLOURS.mutedText)
  local barredLines = alignLines(barred, inRow(ALIGN_X), buttonY)
  local fieldY, limits = (ROW_H - FIELD_H) // 2, labels.NUDGE
  local columns = {
    { field = "x", x = inRow(X_X), w = NUDGE_W, limits = limits },
    { field = "y", x = inRow(Y_X), w = NUDGE_W, limits = limits },
    { field = "size", x = inRow(SIZE_X), w = SIZE_W, limits = labels.SIZE },
  }
  for _, c in ipairs(columns) do
    c.own = controls.numberField(own, c.x, fieldY, c.w, FIELD_H, c.limits.min, c.limits.max, save(c.field), 1)
    c.barred = text(barred, FONTS.body, CENTRE, c.x, 0, c.w, ROW_H)
    set(c.barred, "rgb", COLOURS.mutedText)
  end
  local off = say(layer, "Off on the bar", FONTS.body, LEFT, x + PLACE_X, y, w - PLACE_X, ROW_H, COLOURS.mutedText)
  local colourX = inRow(COLOUR_X)
  say(barred, "Bar", FONTS.body, CENTRE, colourX - 7, 0, 40, ROW_H, COLOURS.mutedText)
  local colour = form.swatch(own, colourX, (ROW_H - form.SWATCH) // 2, tablePopup(bar, x + w, y), {
    choices = labels.COLOURS,
    get = function()
      return e.label(e.id(row)).colour
    end,
    rgbOf = function(value)
      return labels.rgb(value) or labeltable.hudRgb(bar.saved)
    end,
    set = save("colour"),
  }, true)

  return function()
    local id = e.id(row)
    local setting, isOwn = e.label(id)
    local shown = setting.on
    set(own, "hidden", not (shown and isOwn))
    set(barred, "hidden", not shown or isOwn)
    set(off, "hidden", shown or isOwn)
    places.show(shown and labels.shownPlace(setting) or nil, not isOwn, setting.outside)
    if not shown then
      return
    end
    local sideName = setting.outside and "Outside" or "Inside"
    if isOwn then
      controls.showOption(side, setting.outside)
      set(side.label, "content", sideName)
      showAlign(setting.align, labels.aligns(setting))
    else
      set(barredSide, "content", sideName)
      set(barredLines.canvas, "hidden", not labels.aligns(setting))
      barredLines.show(alignIndex(setting.align), COLOURS.mutedText)
    end
    local step = { step = bar.saved.appearance().textStep }
    for _, c in ipairs(columns) do
      local value = setting[c.field]
      if value == "hud" then
        value = cooldowntile.points(id, bar.group().size, step)
      end
      if isOwn then
        c.own.show(value)
      else
        set(c.barred, "content", tostring(value))
      end
    end
    if isOwn then
      colour.show()
    end
  end
end

-- The field for the icon's own name w wide at x, y on layer. A name typed while the Name label is off turns it on for
-- the icon. Returns its redraw.
local function nameField(layer, x, y, w, bar, e)
  local field = controls.inputField(layer, x, y, w, FIELD_H, tileicon.TEXT_MAX)
  -- The ability and the name the field was last given or typed.
  local shownKey, shownText = nil, nil
  controls.onEdit(field, function(_, reason, contents)
    if reason ~= ui.InputFieldActionResult.CONTENT_CHANGE or shownKey ~= e.key() then
      return
    end
    shownText = tileicon.check("text", contents)
    bar.state.sampled = "name"
    e.save("text", shownText)
    local id = e.id(ROWS[#ROWS])
    if shownText ~= nil and not e.label(id).on then
      e.saveLabel(id, "on", true)
    end
  end)
  return function()
    local art, model = e.art(), e.model()
    local own = art and art.text
    set(field, "emptyText", model.short or model.name)
    if shownKey ~= e.key() or shownText ~= own then
      shownKey, shownText = e.key(), own
      draw.forget(field, "content")
      set(field, "content", own or "")
    end
  end
end

-- The panel w wide at x, y on parent, which is height tall, with the icon search over its table on page, whose top left
-- is parent's. bar is src/options/cooldownpage's chosen bar. Returns { show, choose, close, isOpen, follow }: show
-- draws the settings of the bar's chosen icon, hiding the panel while the bar is empty, choose opens the icon search,
-- and close, isOpen and follow are the search's.
function iconpanel.create(parent, page, x, y, w, height, bar)
  local layer = draw.new(ui.Layer, parent)
  draw.size(layer, x + w, height)
  local e = editing(bar)
  draw.rect(layer, COLOURS.line, x, y - 6, w, 1)

  local picker = iconpicker.create(page, x + TABLE_X, y + HEAD_H - 2, w - TABLE_X, {
    shown = function()
      local art = e.art()
      return bar.picture(e.model()).icon, art ~= nil and art.icon ~= nil
    end,
    pick = function(sprite)
      e.save("icon", sprite)
    end,
    find = function(query)
      return bar.findIcons(query), bar.readingItems()
    end,
    reading = bar.readingItems,
  })
  local function choose()
    bar.closePopups()
    picker.open(bar.name(bar.shown(bar.chosen())))
  end

  local title = text(layer, FONTS.body, LEFT, x, y, TITLE_W, BUTTON_H)
  local note = text(layer, FONTS.small, LEFT, x + 240, y, 310, BUTTON_H)
  -- Which of two abilities' settings show, for an icon that shows either.
  local hands = {}
  for i = 2, #showrules.HANDS do
    local choice = showrules.HANDS[i]
    local button = controls.option(layer, choice.label, x + 200 + (i - 2) * 112, y, 106, BUTTON_H, function()
      bar.state.wield = choice.id
      bar.redraw()
    end)
    hands[#hands + 1] = { id = choice.id, button = button }
  end
  local reset = controls.askButton(layer, "Reset this icon", "Click to reset", x + w - 140, y, 140, BUTTON_H, function()
    bar.closePopups()
    bar.saved.resetTileIcon(e.key())
    bar.changed()
  end)

  local top = y + HEAD_H
  local shows = { lookColumn(layer, x, top, bar, e, tablePopup(bar, x + w, 0), choose) }
  draw.rect(layer, COLOURS.line, x + LEFT_W, top, 1, iconpanel.H - HEAD_H)
  local tableX, tableW = x + TABLE_X, w - TABLE_X
  for _, head in ipairs({
    { "Label", 6, 100, LEFT },
    { "Shows", SHOWS_X, SHOWS_W, LEFT },
    { "Place", PLACE_X - 6, PLACES_W + 12, CENTRE },
    { "Align", ALIGN_X - 8, ALIGN_W + 16, CENTRE },
    { "X", X_X, NUDGE_W, CENTRE },
    { "Y", Y_X, NUDGE_W, CENTRE },
    { "Size", SIZE_X - 3, SIZE_W + 6, CENTRE },
    { "Colour", COLOUR_X - 12, form.SWATCH + 24, CENTRE },
  }) do
    say(layer, head[1], FONTS.small, head[4], tableX + head[2], top, head[3], TABLE_HEAD, COLOURS.accent)
  end
  local rowsY = top + TABLE_HEAD
  local function rowY(i)
    return rowsY + (i - 1) * ROW_H
  end
  for i, row in ipairs(ROWS) do
    shows[#shows + 1] = labelRow(layer, tableX, rowY(i), tableW, i, row, bar, e)
  end
  local nameY = rowY(#ROWS + 1)
  say(layer, "Name text", FONTS.body, LEFT, tableX + 6, nameY, SHOWS_X - 8, ROW_H)
  shows[#shows + 1] = nameField(layer, tableX + SHOWS_X, nameY + (ROW_H - FIELD_H) // 2, SHOWS_W, bar, e)
  -- The lowest first, so each list opens over the rows under it.
  for i = #ROWS, 1, -1 do
    local row = ROWS[i]
    local listY = rowY(i) + (ROW_H - BUTTON_H) // 2
    local list = controls.choices(layer, tableX + SHOWS_X, listY, SHOWS_W, BUTTON_H, SHOWS, function(id)
      bar.closePopups()
      e.showLabel(e.id(row), id)
    end)
    shows[#shows + 1] = function()
      local setting, own = e.label(e.id(row))
      list.show(not own and "bar" or setting.on and "own" or "off")
    end
  end

  local panel = { choose = choose, close = picker.close, isOpen = picker.isOpen, follow = picker.follow }
  -- The ability whose settings last showed.
  local shownKey = nil

  function panel.show()
    local key = bar.chosen()
    set(layer, "hidden", key == nil)
    -- A popup changes the icon chosen, so none stays open for the last one.
    if shownKey ~= (key and e.key()) then
      shownKey = key and e.key()
      picker.close()
      bar.popup.close()
    end
    if key == nil then
      return
    end
    local either = presets.BY_HANDS[key] ~= nil and bar.anyHands()
    local name = bar.name(either and key or bar.shown(key))
    set(title, "content", util.cut(name, TITLE_W // NAME_CHAR_W))
    local locked = bar.missing(e.key()) ~= nil
    local needs = bar.group().shared and presets.NEEDS_STYLE[key]
    local why = locked and "Not unlocked, so not on your HUD" or needs and "Shows only with a " .. needs .. " weapon"
    set(note, "content", why or "Changes show on every bar with this icon")
    set(note, "rgb", why and COLOURS.accent or COLOURS.mutedText)
    set(note, "hidden", either)
    for _, choice in ipairs(hands) do
      draw.hideAll({ choice.button.bg, choice.button.label, choice.button.canvas }, not either)
      controls.showOption(choice.button, choice.id == bar.hands())
    end
    reset.group.set("hidden", e.art() == tileicon.START[e.key()])
    for _, show in ipairs(shows) do
      show()
    end
    picker.redraw()
  end

  return panel
end

return iconpanel
