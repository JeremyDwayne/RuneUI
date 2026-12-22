-- The options window's settings pages: Style and Nameplates, each with a preview strip of HUD elements, drawn by
-- src/view from sample models over a Dark or Light backdrop, fixed above its settings: Text, Unit frames and Out of
-- combat on Style, and which names show and how plates look on Nameplates. Damage meter is a plain page, as are
-- Windows, Action bars and Hidden interfaces, the game interfaces RuneUI changes.
-- Choices are the game's radio groups, switches its check boxes and numbers steppers of game buttons. The settings
-- scroll by pixels inside a clipping layer, moved by the wheel and a scrollbar. Rows wholly out of view hide, a text
-- field reaching past the layer's edge shows no text, and a click on a hit area of RuneUI's own lands only where its
-- row shows. Every change saves, then redraws the preview and the HUD.
local autohide = require("src/autohide")
local bossnames = require("src/bossnames")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local frames = require("src/frames")
local labeltable = require("src/labeltable")
local plateView = require("src/plate")
local scrollbar = require("src/scrollbar")
local savedappearance = require("src/savedappearance")
local savedgroups = require("src/savedgroups")
local style = require("src/style")
local windowframes = require("src/windowframes")
local windowpicker = require("src/windowpicker")

local appearancepage = {}

local set = draw.set
local rect = draw.rect
local text = draw.windowText
local hitArea = draw.hitArea
local on = draw.on
local FONTS = draw.FONTS
local COLOURS = draw.WINDOW

local STRIP_H = 168
-- The width of a font choice in a row of every family.
local FONT_W = 104
-- Preview backdrops: black or light lilac.
local BACKDROPS = {
  { id = "dark", label = "Dark", rgb = 0x15120f },
  { id = "light", label = "Light", rgb = 0xd8c6da },
}
local ROW_H = 50
local HEADING_H = 40
local END_SPACE = 32
local MARGIN = 16
local OPTION_H = 28
-- A check box's side.
local CHECK = 24
local COLUMNS_H = 30
-- The Action bars page's table: the Fade, Opacity and Show on hover columns' widths, right to left from
-- the row's right edge, and the width each check box centres in.
local HOVER_COL = 120
local OPACITY_COL = 136
local FADE_COL = 96
local TOGGLE_W = 72
local ACTION_BAR_NAMES = { "Main bar", "Action bar 2", "Action bar 3", "Action bar 4", "Action bar 5" }
-- A colour row's bar, which opens the src/colourpicker popup.
local COLOUR_BAR_W = 240
local COLOUR_BAR_H = 26
-- What the Windows page's Game chip draws in: the game's frame and background browns.
local GAME_SWATCHES = { windowFrameColour = 0x8a7448, windowBackgroundColour = 0x3a2f1f }

-- Sample models the preview draws: tiles with keybinds on light and dark icons, one cooling with its buff running, one
-- in the global cooldown and one queued, an aura with its timer, and the two unit frames.
local SAMPLE_TILES = {
  {
    key = "A",
    name = "Living Death",
    initials = "LD",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_LIVING_DEATH,
    keybind = "T",
    ready = true,
    passive = true,
  },
  {
    key = "B",
    name = "Death Skulls",
    initials = "DS",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_SKULLS,
    keybind = "R",
    ready = true,
    passive = true,
  },
  {
    key = "C",
    name = "Split Soul",
    initials = "SS",
    icon = id.Sprite.SPELL_ICON_NECROMANCY_SPLIT_SOUL,
    keybind = "V",
    remaining = 12,
    ready = false,
    buff = { sprite = 0, text = "9", left = 9, full = 12, fill = 0.75 },
  },
  {
    key = "D",
    name = "Touch of Death",
    initials = "TD",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_TOUCH,
    keybind = "2",
    ready = true,
  },
  {
    key = "E",
    name = "Soul Sap",
    initials = "SS",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_SOUL_SAP,
    keybind = "Q",
    ready = true,
    queued = true,
    passive = true,
  },
}
local SAMPLE_GLOBAL = { start = 0, remaining = 1.2, length = 1.8, still = true }
local SAMPLE_AURAS =
  { { sprite = id.Sprite.BUFF_ICON_ANCIENT_MAGICKS_INCITE_FEAR, text = "4m", left = 240, full = 300, fill = 0.8 } }
local SAMPLE_PLAYER = {
  available = true,
  name = "Player",
  lifepoints = 12242,
  lifepointsLabel = "12,242/15,695",
  prayerValue = 640,
  prayerLabel = "64/99",
}
local SAMPLE_TARGET = { target = 1, name = "Rasial", lifepointsLabel = "58,000", healthPercent = 58 }
-- The Nameplates preview's names, each with the plates colour it takes and the bottom centre it stands at.
local SAMPLE_PLATES = {
  { name = "Mirelle", tier = "name", x = 140, y = 70 },
  { name = "Rasial, the First Necromancer", tier = "boss", x = 380, y = 70 },
  { name = "Aviansie", tier = "enemy", x = 140, y = 130 },
  { name = "Werewolf", tier = "idle", x = 380, y = 130 },
}
local TILE_SIZE = 36
local PREVIEW_X = 20
local PREVIEW_Y = 14
local PREVIEW_GAP = 6
local TEXTURES = {
  { id = "flat", label = "Flat" },
  { id = "vertical", label = "Vertical" },
  { id = "horizontal", label = "Horizontal" },
}
-- The Windows page's Add window and Remove buttons, and its popup's size; the popup opens under the Overrides
-- heading.
local ADD_W = 120
local ADD_H = 28
local SHOW_ALL_W = 120
local REMOVE_W = 90
local PICKER_W = 360
local PICKER_H = 330
local RESET_W = 160
-- The Style page's highlight rows: each highlight's name, and the borders it can take, if any.
local HIGHLIGHT_ROWS = {
  { kind = "run", label = "Running buff", borders = style.RUN_BORDERS },
  { kind = "next", label = "Next hit buffed", borders = style.HIGHLIGHT_BORDERS },
  { kind = "ready", label = "Ready", borders = style.HIGHLIGHT_BORDERS },
  { kind = "queued", label = "Queued or key pressed" },
}
-- Every window frame by name.
local FRAMES = {}
for _, frame in ipairs(windowframes) do
  FRAMES[frame.name] = frame
end

-- A settings page on page, width by height, with a preview strip above its rows unless plain is true. deps: { saved =
-- src/settings, view = src/view, tooltip = view.tooltip, auraInfo(sprite), tracker = src/cooldowns tracker for the
-- equipped style, refresh() redrawing the HUD }. define(b) builds the preview's elements on b.preview, nil on a plain
-- page, and the rows through b, and returns drawPreview(look, appearance). b holds the scrolling rows, each a new row
-- with a control at its right end: a heading, a settingRow with a label alone, a choiceSetting, checkSetting or
-- stepperSetting bound to an appearance field, a stepperRow bound to value and save callbacks, a colour row, a columns
-- row of headings and labels(rows, role), a row holding the src/labeltable of appearance labels; and controls added to
-- a row: checkSettingOn for a field, checkOn and stepperOn for callbacks. choose saves a field, changed redraws after a
-- save outside the appearance, and rowRight is the right edge controls end at. hideRow(row, hidden) takes a row out of
-- the stack or puts it back and restacks the rows, shows(row, y) says whether a click at y in row lands where it shows,
-- top(row) is where row's top shows on the page, wheel(c) scrolls by the wheel over c, and popup(p) puts p, { close,
-- isOpen, follow, cancel, destroy } built on b.layer, the page, under the page's Esc, frame and close. Returns { open,
-- scroll, scrollTo, follow, cancel, destroy, closePopup, popupOpen }: open redraws the page from settings, scroll() is
-- how far the rows are scrolled and scrollTo(y) scrolls them. follow runs every frame to move a held scrollbar thumb
-- or popup press, cancel ends one, and destroy frees what the scrollbars and popups built.
local function settingsPage(page, width, height, deps, define, plain)
  local saved = deps.saved
  local redraw

  -- Option rows -------------------------------------------------------------------------------------------

  -- Every choice row, each { radio = controls.radio, field }, and every stepper's and check box's redraw.
  local choiceRows = {}
  local steppers = {}

  local function showChoices()
    local appearance = saved.appearance()
    for _, row in ipairs(choiceRows) do
      row.radio.show(appearance[row.field])
    end
    for _, show in ipairs(steppers) do
      show(appearance)
    end
  end

  -- The page's popups, each { close, isOpen, follow, cancel, destroy }, and the colour popup when built.
  local popups = {}
  local colourPopup = nil

  -- Saves value to the appearance field and redraws, unless the field already holds it.
  local function choose(field, value)
    if value == saved.appearance()[field] then
      return
    end
    saved.setAppearance(field, value)
    redraw()
    deps.refresh()
  end

  -- A row's background, which takes clicks, and its label on parent at x, y, w wide and ROW_H tall. Returns the
  -- background.
  local function rowBox(parent, x, y, w, label, shade)
    local bg = hitArea(rect(parent, shade and COLOURS.rowAlt or COLOURS.row, x, y, w, ROW_H))
    local t = text(parent, FONTS.body, ui.AlignMode.TOPLEFT, x + 16, y, 200, ROW_H)
    set(t, "content", label)
    return bg
  end

  -- A radio group of choices, { { id, label } }, in columns optionW wide ending at right, choosing the saved
  -- appearance field. Returns the controls.radio.
  local function options(parent, right, y, choices, field, optionW)
    local w = #choices * optionW
    local radio = controls.radio(
      parent,
      right - w,
      y + (ROW_H - OPTION_H) // 2,
      w,
      OPTION_H,
      choices,
      #choices,
      function(value)
        choose(field, value)
      end
    )
    choiceRows[#choiceRows + 1] = { radio = radio, field = field }
    return radio
  end

  -- A check box at x in a row at y on parent, ticked while ticked(appearance) holds; onToggle(ticked) takes the
  -- player's tick. Returns the controls.check.
  local function checkAt(parent, x, y, ticked, onToggle)
    local box = controls.check(parent, x, y + (ROW_H - CHECK) // 2, CHECK, onToggle)
    steppers[#steppers + 1] = function(appearance)
      box.show(ticked(appearance))
    end
    return box
  end

  -- A check box centred in w from x, ticked while the boolean appearance field is true.
  local function checkBox(parent, x, y, w, field)
    return checkAt(parent, x + (w - CHECK) // 2, y, function(appearance)
      return appearance[field] == true
    end, function(ticked)
      choose(field, ticked)
    end)
  end

  -- Preview strip -----------------------------------------------------------------------------------------

  -- Where the settings start: under the strip and its edge, or at the top of a plain page.
  local viewY = plain and 0 or STRIP_H + 1
  local preview = nil
  local function showBackdrop() end
  if not plain then
    local backdrop = hitArea(rect(page, COLOURS.panel, 0, 0, width, STRIP_H))
    preview = draw.new(ui.Layer, page)
    preview:SetSize(width, STRIP_H)
    rect(page, COLOURS.border, 0, STRIP_H, width, 1)
    local backdropChoice = "dark"
    local backdropRadio

    function showBackdrop()
      set(backdrop, "rgb", style.find(BACKDROPS, backdropChoice).rgb)
      backdropRadio.show(backdropChoice)
    end

    backdropRadio = controls.radio(page, width - 86, 8, 78, 52, BACKDROPS, 1, function(value)
      backdropChoice = value
      showBackdrop()
    end)
  end

  -- Scrolling settings ------------------------------------------------------------------------------------

  local viewH = height - viewY
  local viewport = draw.new(ui.Layer, page)
  draw.pos(viewport, 0, viewY)
  draw.size(viewport, width, viewH)
  local viewportBg = hitArea(rect(viewport, COLOURS.panel, 0, 0, width, viewH))
  local content = draw.new(ui.Layer, viewport)
  local rowW = width - 2 * MARGIN - scrollbar.WIDTH - 4
  local rowRight = MARGIN + rowW - 12
  -- Rows from the top: { layer, y, h, fields }, the content's height and how far it is scrolled. Each of fields
  -- is { y, h, clip(clipped) }, a text field y px down its row and h tall, whose clip blanks its text.
  local rows = {}
  local contentH = 0
  local scroll = 0
  local bar

  local function scrollTo(y)
    if colourPopup ~= nil and y ~= scroll then
      colourPopup.close()
    end
    scroll = bar.set(y, contentH)
    draw.pos(content, 0, -scroll)
    for _, row in ipairs(rows) do
      set(row.layer, "hidden", row.hidden or row.y + row.h <= scroll or row.y >= scroll + viewH)
      -- The client clips a text field's box to the layer but not its text.
      for _, f in ipairs(row.fields) do
        local top = row.y + f.y - scroll
        f.clip(top < 0 or top + f.h > viewH)
      end
    end
  end

  bar = scrollbar.create(viewport, width - scrollbar.WIDTH - 4, 0, viewH, scrollTo)
  local wheel = bar.wheel
  wheel(viewportBg)

  -- A layer at the content's end, h tall, which hides once scrolled wholly out of view. relayout places it.
  local function addRow(h)
    local row = { layer = draw.new(ui.Layer, content), h = h, fields = {} }
    rows[#rows + 1] = row
    return row
  end

  -- Stacks the shown rows at their heights, with END_SPACE below the last, and keeps the scroll in range.
  local function relayout()
    local y = 0
    for _, row in ipairs(rows) do
      row.y = y
      draw.pos(row.layer, 0, y)
      draw.size(row.layer, width, row.h)
      y = y + (row.hidden and 0 or row.h)
    end
    contentH = y + END_SPACE
    draw.size(content, width, contentH)
    scrollTo(scroll)
  end

  -- Whether a click at y inside row's layer lands where the viewport shows it.
  local function shows(row, y)
    local top = row.y + y - scroll
    return top >= 0 and top < viewH
  end

  local shade = false

  local function heading(label)
    local row = addRow(HEADING_H)
    local t = text(row.layer, FONTS.smallSeconds, ui.AlignMode.TOPLEFT, MARGIN, 14, rowW, HEADING_H - 14)
    set(t, "content", label)
    set(t, "rgb", COLOURS.accent)
    shade = false
    return row
  end

  -- A settings row with its label, whose background takes the wheel.
  local function settingRow(label)
    local row = addRow(ROW_H)
    wheel(rowBox(row.layer, MARGIN, 0, rowW, label, shade))
    shade = not shade
    return row
  end

  -- A settings row with a radio group at its right choosing field from choices; returns the controls.radio.
  local function choiceSetting(label, choices, field, optionW)
    local radio = options(settingRow(label).layer, rowRight, 0, choices, field, optionW)
    wheel(radio.group)
    return radio
  end

  -- A controls.stepper at x on row, from low to high in steps of step: value(appearance) gives the number shown and
  -- save(n) takes a new one. Returns its fade(faded), which dims the stepper while the setting has no effect.
  local function stepperOn(row, x, low, high, step, value, save)
    local s = controls.stepper(row.layer, x, (ROW_H - OPTION_H) // 2, low, high, step, save)
    wheel(s.buttons[1])
    wheel(s.buttons[2])
    wheel(s.field)
    row.fields[#row.fields + 1] = { y = s.fieldY, h = s.fieldH, clip = s.clip }
    steppers[#steppers + 1] = function(appearance)
      s.show(value(appearance))
    end
    return s.fade
  end

  -- A settings row with a stepper at its right, as stepperOn takes, in steps of step or 1. Returns the row, whose
  -- fade(faded) dims the stepper.
  local function stepperRow(label, low, high, value, save, step)
    local row = settingRow(label)
    row.fade = stepperOn(row, rowRight - controls.STEPPER_W, low, high, step or 1, value, save)
    return row
  end

  -- A check box centred in w at x on row, ticked while the boolean appearance field is true. Returns its
  -- fade(faded).
  local function checkSettingOn(row, x, w, field)
    local box = checkBox(row.layer, x, 0, w, field)
    wheel(box.check)
    return box.fade
  end

  -- A check box at x on row, as checkAt takes.
  local function checkOn(row, x, ticked, onToggle)
    wheel(checkAt(row.layer, x, 0, ticked, onToggle).check)
  end

  -- A settings row with a check box at its right for the boolean appearance field. Returns its fade(faded).
  local function checkSetting(label, field)
    return checkSettingOn(settingRow(label), rowRight - CHECK, CHECK, field)
  end

  -- A row of column labels, each { label, x, w } centred over its column, under the first, which sits left.
  local function columns(heads)
    local row = addRow(COLUMNS_H)
    for i, head in ipairs(heads) do
      local align = i == 1 and ui.AlignMode.TOPLEFT or ui.AlignMode.CENTRE
      local t = text(row.layer, FONTS.small, align, head[2], 0, head[3], COLUMNS_H)
      set(t, "content", head[1])
      set(t, "rgb", COLOURS.mutedText)
    end
  end

  -- A stepper row for the appearance field, from low to high in steps of step or 1.
  local function stepperSetting(label, field, low, high, step)
    return stepperRow(label, low, high, function(appearance)
      return appearance[field]
    end, function(n)
      choose(field, n)
    end, step)
  end

  -- Each colour row's redraw, given the appearance, and the field whose popup is open.
  local colourRows = {}
  local openField = nil

  -- Builds the page's colour popup unless it is built.
  local function buildColourPopup()
    if colourPopup == nil then
      colourPopup = colourpicker.create(page, {
        w = width,
        h = height,
        closed = function()
          openField = nil
          redraw()
        end,
      })
      popups[#popups + 1] = colourPopup
    end
  end

  -- Saves a colour field's value, and keeps a hex number among the recent colours.
  local function commitColour(field, value)
    saved.setAppearance(field, value)
    if type(value) == "number" then
      saved.addRecentColour(value)
    end
    redraw()
    deps.refresh()
  end

  -- A colour row choosing field from choices, each { id, label }, or a hex number: a bar in the colour with its
  -- name, or its hex, that opens the colour popup under it, or over it near the page's foot, with a white ring
  -- while open. rgbOf(value) is the colour of a choice's id or a saved value.
  local function colourRow(label, field, choices, rgbOf)
    local row = settingRow(label)
    local barX = rowRight - COLOUR_BAR_W
    local barY = (ROW_H - COLOUR_BAR_H) // 2
    local canvas = draw.new(ui.Canvas, row.layer)
    draw.pos(canvas, barX - 2, barY - 2)
    draw.size(canvas, COLOUR_BAR_W + 4, COLOUR_BAR_H + 4)
    local hit = hitArea(rect(row.layer, COLOURS.border, barX, barY, COLOUR_BAR_W, COLOUR_BAR_H))
    set(hit, "alpha", 0)
    wheel(hit)
    local setting = {
      choices = choices,
      rgbOf = rgbOf,
      value = function()
        return saved.appearance()[field]
      end,
      preview = function(value)
        saved.previewAppearance(field, value)
        redraw()
        deps.refresh()
      end,
      commit = function(value)
        commitColour(field, value)
      end,
      recent = saved.recentColours,
    }
    on(hit, "ONCLICK", function(_, _, y)
      if not shows(row, barY + y) then
        return
      end
      local top = viewY + row.y - scroll + barY
      colourPopup.openBeside(rowRight, top, top + COLOUR_BAR_H, setting)
      openField = field
      redraw()
    end)
    -- The value, colour and ring last drawn, so a redraw that changes none of them writes nothing.
    local drawn = nil
    colourRows[field] = function(appearance)
      local value = appearance[field]
      local rgb = rgbOf(value)
      local ring = openField == field
      local key = tostring(value) .. ":" .. rgb .. ":" .. tostring(ring)
      if key == drawn then
        return
      end
      drawn = key
      local choice = type(value) == "string" and style.find(choices, value)
      local name = choice and choice.label or style.formatHex(rgb)
      canvas:Clear()
      canvas:AddRectangle(0, 0, COLOUR_BAR_W + 4, COLOUR_BAR_H + 4, draw.opaque(COLOURS.border))
      local edge = ring and COLOURS.ring or COLOURS.mutedText
      canvas:AddRectangle(1, 1, COLOUR_BAR_W + 2, COLOUR_BAR_H + 2, draw.opaque(edge))
      local inset = ring and 3 or 2
      canvas:AddRectangle(inset, inset, COLOUR_BAR_W + 4 - 2 * inset, COLOUR_BAR_H + 4 - 2 * inset, draw.opaque(rgb))
      draw.addEdgedText(canvas, 2, 2, COLOUR_BAR_W, COLOUR_BAR_H, name, FONTS.small, 0xffffff, COLOURS.border)
    end
    buildColourPopup()
  end

  -- Each label table's redraw.
  local labelTables = {}

  -- A row holding the src/labeltable of list, each { id, label }, for labels saved with the appearance, whose text
  -- roles role(id) gives. Clicks on a row scrolled out of view do nothing, and its colour opens the page's colour
  -- popup.
  local function labelRows(list, role)
    local row = addRow(labeltable.height(#list))
    buildColourPopup()
    local function lands(top, h)
      return shows(row, top) and shows(row, top + h - 1)
    end
    local t = labeltable.create(row.layer, MARGIN, 0, rowW, list, {
      popup = {
        shows = colourPopup.shows,
        openBeside = function(right, top, bottom, setting)
          local offset = viewY + row.y - scroll
          colourPopup.openBeside(right, offset + top, offset + bottom, setting)
        end,
        close = colourPopup.close,
      },
      value = function(labelID)
        return saved.appearance().labels[labelID]
      end,
      set = function(labelID, field, value, unsaved)
        if saved.setElementLabel(labelID, field, value, unsaved) then
          redraw()
          deps.refresh()
        end
      end,
      points = function(labelID)
        return style.ROLES[role(labelID)] + saved.appearance().textStep
      end,
      hudRgb = function()
        return style.find(style.TEXT_COLOURS, saved.appearance().textColour).rgb
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
      wheel = wheel,
      lands = lands,
      moved = function()
        scrollTo(scroll)
      end,
    })
    for _, f in ipairs(t.fields) do
      row.fields[#row.fields + 1] = f
    end
    labelTables[#labelTables + 1] = t.show
    return row
  end

  local drawPreview = define({
    layer = page,
    preview = preview,
    rowRight = rowRight,
    heading = heading,
    settingRow = settingRow,
    choiceSetting = choiceSetting,
    checkSetting = checkSetting,
    stepperSetting = stepperSetting,
    stepperRow = stepperRow,
    checkSettingOn = checkSettingOn,
    checkOn = checkOn,
    stepperOn = stepperOn,
    columns = columns,
    colour = colourRow,
    labels = labelRows,
    choose = choose,
    shows = shows,
    -- Where row's top shows on the page.
    top = function(row)
      return viewY + row.y - scroll
    end,
    wheel = wheel,
    hideRow = function(row, hidden)
      row.hidden = hidden
      relayout()
    end,
    popup = function(p)
      popups[#popups + 1] = p
    end,
    -- Redraws the page and the HUD after a change saved outside the appearance, such as a marker.
    changed = function()
      redraw()
      deps.refresh()
    end,
  })

  bar.grip(page, width - scrollbar.WIDTH - 4, viewY)
  relayout()

  function redraw()
    local appearance = saved.appearance()
    local look = style.look(appearance, deps.tracker.style())
    drawPreview(look, appearance)
    for _, drawRow in pairs(colourRows) do
      drawRow(appearance)
    end
    for _, show in ipairs(labelTables) do
      show()
    end
    if colourPopup ~= nil then
      colourPopup.redraw()
    end
    showChoices()
  end

  return {
    open = function()
      redraw()
      showBackdrop()
      scrollTo(scroll)
    end,
    scroll = function()
      return scroll
    end,
    scrollTo = scrollTo,
    follow = function()
      bar.follow()
      for _, p in ipairs(popups) do
        p.follow()
      end
    end,
    cancel = function()
      bar.cancel()
      for _, p in ipairs(popups) do
        p.cancel()
      end
    end,
    destroy = function()
      bar.destroy()
      for _, p in ipairs(popups) do
        p.destroy()
      end
    end,
    closePopup = function()
      for _, p in ipairs(popups) do
        p.close()
      end
    end,
    popupOpen = function()
      for _, p in ipairs(popups) do
        if p.isOpen() then
          return true
        end
      end
      return false
    end,
  }
end

-- The Style page; see settingsPage.
function appearancepage.create(page, width, height, deps)
  local view = deps.view
  return settingsPage(page, width, height, deps, function(b)
    local tiles = view.cooldownGroup(b.preview, deps.tooltip)
    tiles.configure(savedgroups.bar({ size = TILE_SIZE, perRow = #SAMPLE_TILES, readyBorder = true }))
    local aura = view.auraRow(b.preview, view.AURA_STYLES.combatBuffs, deps.tooltip, deps.auraInfo)
    local player = view.playerFrame(b.preview)
    local target = view.targetFrame(b.preview)
    local elements = { tiles, aura, player, target }

    b.heading("Text")
    b.choiceSetting("Font", style.FAMILIES, "font", FONT_W)
    b.stepperRow("Text size", savedappearance.TEXT_SIZE.min, savedappearance.TEXT_SIZE.max, function(appearance)
      return style.ROLES.body + appearance.textStep
    end, function(n)
      b.choose("textStep", n - style.ROLES.body)
    end)
    b.choiceSetting("Text edge", style.EDGES, "edge", 150)
    b.choiceSetting("Text colour", style.TEXT_COLOURS, "textColour", 130)

    b.heading("Cooldown icons")
    b.checkSetting("Global cooldown swipe", "globalSwipe")
    local swipe = savedappearance.SWIPE_OPACITY
    local swipeOpacity =
      b.stepperSetting("Swipe opacity %", "swipeOpacity", swipe.min, swipe.max, savedappearance.OPACITY_STEP)

    b.heading("Unit frames")
    for _, row in ipairs({
      { "Player colour", "playerColour" },
      { "Target colour", "targetColour" },
      { "Prayer colour", "prayerColour" },
    }) do
      b.colour(row[1], row[2], style.BAR_COLOURS, function(value)
        return style.barRgb(row[2], value, deps.tracker.style())
      end)
    end
    b.choiceSetting("Bar texture", TEXTURES, "texture", 120)
    b.choiceSetting("Frame border", style.BORDERS, "border", 120)
    b.choiceSetting("Lifepoints text", frames.LIFEPOINTS, "lifepoints", 140)
    b.choiceSetting("Prayer text", frames.PRAYER, "prayerText", 140)
    local frameW, frameH = savedappearance.FRAME_WIDTH, savedappearance.FRAME_HEIGHT
    for _, frame in ipairs({ { "player", "Player" }, { "target", "Target" } }) do
      b.stepperSetting(frame[2] .. " frame width", frame[1] .. "Width", frameW.min, frameW.max)
      b.stepperSetting(frame[2] .. " frame height", frame[1] .. "Height", frameH.min, frameH.max)
    end
    local prayerH = savedappearance.PRAYER_HEIGHT
    b.stepperSetting("Prayer bar height", "prayerHeight", prayerH.min, prayerH.max)

    -- The unit frames' labels, with a button that puts them back.
    local frameLabels = savedappearance.LABEL_GROUPS.frames
    local labelsHead = b.heading("Labels")
    local labelsResetY = HEADING_H - ADD_H - 4
    b.wheel(
      controls.button(
        labelsHead.layer,
        "Reset labels",
        b.rowRight - RESET_W,
        labelsResetY,
        RESET_W,
        ADD_H,
        "dark",
        function(_, cy)
          if b.shows(labelsHead, labelsResetY + cy) then
            deps.saved.resetElementLabels(frameLabels)
            b.changed()
          end
        end
      ).bg
    )
    b.labels(frameLabels, function(labelID)
      return labelID == "playerPrayer" and "small" or "body"
    end)

    -- Every highlight's colour and border, set once for the whole HUD.
    local head = b.heading("Highlights")
    local resetY = HEADING_H - ADD_H - 4
    local function reset(_, cy)
      if b.shows(head, resetY + cy) then
        for _, field in ipairs(savedappearance.HIGHLIGHTS) do
          deps.saved.setAppearance(field, nil)
        end
        b.changed()
      end
    end
    local resetX = b.rowRight - RESET_W
    b.wheel(controls.button(head.layer, "Reset highlights", resetX, resetY, RESET_W, ADD_H, "dark", reset).bg)
    for _, row in ipairs(HIGHLIGHT_ROWS) do
      local field = row.kind .. "Colour"
      b.colour(row.label, field, style.HIGHLIGHT_COLOURS, function(value)
        return style.colourRgb(value, style.HIGHLIGHT_GOLD, nil)
      end)
      if row.borders ~= nil then
        b.choiceSetting(row.label .. " border", row.borders, row.kind .. "Border", 92)
      end
    end
    b.checkSetting("Border when missing or running out", "upkeepBorder")
    b.checkSetting("Flash when running out", "endFlash")

    b.heading("Out of combat")
    b.choiceSetting("HUD out of combat", autohide.MODES, "outOfCombat", 90)
    local opacity = savedappearance.HUD_OPACITY
    local fadeOpacity =
      b.stepperSetting("Faded opacity %", "outOfCombatOpacity", opacity.min, opacity.max, savedappearance.OPACITY_STEP)
    local fadeWithTarget = b.checkSetting("Show while you have a target", "showWithTarget")

    return function(look, appearance)
      swipeOpacity.fade(not appearance.globalSwipe)
      fadeOpacity.fade(appearance.outOfCombat ~= "fade")
      fadeWithTarget(appearance.outOfCombat == "show")
      view.setLook(elements, look)
      tiles.update(SAMPLE_TILES, 0, SAMPLE_GLOBAL)
      aura.update(SAMPLE_AURAS, false)
      player.update(frames.player(SAMPLE_PLAYER, appearance.lifepoints, appearance.prayerText))
      target.update(frames.target(SAMPLE_TARGET, appearance.lifepoints))
      local tilesW = #SAMPLE_TILES * (TILE_SIZE + 2) - 2
      draw.pos(tiles.layer, PREVIEW_X, PREVIEW_Y)
      draw.pos(aura.layer, PREVIEW_X + tilesW + 2 * PREVIEW_GAP - aura.bounds.x, PREVIEW_Y - aura.bounds.y)
      local framesY = PREVIEW_Y + TILE_SIZE + 2 * PREVIEW_GAP
      draw.pos(player.layer, PREVIEW_X, framesY)
      draw.pos(target.layer, PREVIEW_X + player.width + PREVIEW_GAP, framesY)
    end
  end)
end

-- The Nameplates page: whether names show over players and over attackable NPCs, whether bosses show short names,
-- and the names' font, size, edge and colours, with a sample of each colour in the preview; see settingsPage.
function appearancepage.nameplates(page, width, height, deps)
  return settingsPage(page, width, height, deps, function(b)
    local views = {}
    for i in ipairs(SAMPLE_PLATES) do
      views[i] = plateView.create(b.preview)
    end

    b.heading("Names")
    b.checkSetting("Names over players' heads", "nameplates")
    b.checkSetting("Names over enemies", "enemyNames")
    b.checkSetting("Short boss names", "shortBossNames")
    -- The enemies hidden from the right click menu, all shown again by the button.
    local hiddenRow = b.settingRow("Hidden enemies")
    local showY = (ROW_H - ADD_H) // 2
    local showAll = controls.button(
      hiddenRow.layer,
      "",
      b.rowRight - SHOW_ALL_W,
      showY,
      SHOW_ALL_W,
      ADD_H,
      "dark",
      function(_, cy)
        if b.shows(hiddenRow, showY + cy) then
          deps.saved.showNpcs()
          b.changed()
        end
      end
    )
    b.wheel(showAll.bg)

    b.heading("Text")
    b.choiceSetting("Font", style.FAMILIES, "plateFont", FONT_W)
    local size = savedappearance.TEXT_SIZE
    b.stepperSetting("Text size", "plateTextSize", size.min, size.max)
    b.choiceSetting("Text edge", style.EDGES, "plateEdge", 150)
    local function plateColour(label, field)
      b.colour(label, field, style.PLATE_COLOURS, function(value)
        return style.colourRgb(value, style.DEFAULT_COLOURS[field], nil)
      end)
    end

    b.heading("Colours")
    plateColour("Other players", "plateNameColour")
    plateColour("Bosses", "plateBossColour")
    plateColour("Fighting you", "plateEnemyColour")
    plateColour("Not fighting you", "plateIdleColour")

    return function(look)
      local count = deps.saved.hiddenNpcCount()
      draw.set(showAll.label, "content", count > 0 and "Show " .. count .. " hidden" or "None hidden")
      for i, sample in ipairs(SAMPLE_PLATES) do
        views[i].setLook(look.plates)
        local name = look.plates.shortNames and bossnames.short(sample.name) or sample.name
        views[i].show(name, look.plates[sample.tier])
        views[i].place(sample.x, sample.y)
      end
    end
  end)
end

-- The Action bars page: a switch over every action bar's fading, and whether each game action bar fades, to
-- what opacity, and shows at full on hover; see settingsPage.
function appearancepage.actionBars(page, width, height, deps)
  return settingsPage(page, width, height, deps, function(b)
    b.checkSetting("Fade action bars", "fadeBars")
    local right = b.rowRight
    local hoverX = right - HOVER_COL
    local opacityX = hoverX - OPACITY_COL
    local fadeX = opacityX - FADE_COL
    b.columns({
      { "Bar", 32, 200 },
      { "Fade", fadeX, FADE_COL },
      { "Opacity %", opacityX, OPACITY_COL },
      { "Show on hover", hoverX, HOVER_COL },
    })
    -- Each bar's fade(faded) for its opacity stepper and hover toggle, dimmed while the bar is not faded, and for
    -- its Fade toggle, dimmed while Fade action bars is off.
    local barFades = {}
    local fadeToggles = {}
    for bar, name in ipairs(ACTION_BAR_NAMES) do
      local row = b.settingRow(name)
      local opacity = "barOpacity" .. bar
      fadeToggles[bar] = b.checkSettingOn(row, fadeX + (FADE_COL - TOGGLE_W) // 2, TOGGLE_W, "fadeBar" .. bar)
      local step = savedappearance.OPACITY_STEP
      local fadeStepper = b.stepperOn(row, opacityX + (OPACITY_COL - controls.STEPPER_W) // 2, 0, 100, step, function(a)
        return a[opacity]
      end, function(n)
        b.choose(opacity, n)
      end)
      local fadeHover = b.checkSettingOn(row, hoverX + (HOVER_COL - TOGGLE_W) // 2, TOGGLE_W, "hoverBar" .. bar)
      barFades[bar] = function(faded)
        fadeStepper(faded)
        fadeHover(faded)
      end
    end
    local hoverAll = b.checkSettingOn(
      b.settingRow("Hover shows all bars"),
      hoverX + (HOVER_COL - TOGGLE_W) // 2,
      TOGGLE_W,
      "hoverAllBars"
    )

    return function(_, appearance)
      local barsOff = not appearance.fadeBars
      for bar, fade in ipairs(barFades) do
        fade(barsOff or not appearance["fadeBar" .. bar])
        fadeToggles[bar](barsOff)
      end
      hoverAll(barsOff)
    end
  end, true)
end

-- The Hidden interfaces page: whether the game's target panel, cast bar and buff bars stay hidden while RuneUI
-- draws its own; see settingsPage.
function appearancepage.hidden(page, width, height, deps)
  return settingsPage(page, width, height, deps, function(b)
    b.checkSetting("Hide default target panel", "hideTargetPanel")
    b.checkSetting("Hide game cast bar", "hideCastBar")
    b.checkSetting("Hide game buff bars", "hideBuffBars")
    return function() end
  end, true)
end

-- The Damage meter page's tabs, their width and the space they take above the page under them.
local METER_TABS = { { id = "settings", label = "Settings" }, { id = "labels", label = "Labels" } }
local METER_TAB_W = 140
local METER_TABS_H = 46

-- The Damage meter page: two tabs, Settings, with whether the meter shows, its rate, whether it lists abilities, how it
-- shows while the HUD is in its out of combat state with the opacity it fades to, and a button that runs deps.history
-- to open the fight history, and Labels, with the table of its header's labels, built on the tab's first visit; see
-- settingsPage.
function appearancepage.meter(page, width, height, deps)
  local saved = deps.saved
  local settingsLayer = draw.new(ui.Layer, page)
  draw.pos(settingsLayer, 0, METER_TABS_H)
  draw.size(settingsLayer, width, height - METER_TABS_H)
  local settings = settingsPage(settingsLayer, width, height - METER_TABS_H, deps, function(b)
    b.checkSetting("Show the damage meter", "meter")
    b.choiceSetting("Rate", style.METER_RATES, "meterRate", 80)
    b.checkSetting("Show abilities", "meterAbilities")
    b.choiceSetting("Out of combat", autohide.MODES, "meterOutOfCombat", 90)
    local opacity = savedappearance.HUD_OPACITY
    local fadeOpacity =
      b.stepperSetting("Faded opacity %", "meterOpacity", opacity.min, opacity.max, savedappearance.OPACITY_STEP)
    local historyRow = b.settingRow("Saved boss fights")
    local openY = (ROW_H - ADD_H) // 2
    local open = controls.button(
      historyRow.layer,
      "Fight history",
      b.rowRight - SHOW_ALL_W,
      openY,
      SHOW_ALL_W,
      ADD_H,
      "dark",
      function(_, cy)
        if b.shows(historyRow, openY + cy) then
          deps.history()
        end
      end
    )
    b.wheel(open.bg)
    return function(_, appearance)
      fadeOpacity.fade(appearance.meterOutOfCombat ~= "fade")
    end
  end, true)

  local tab = "settings"
  local tabButtons = {}
  local labelsLayer, labelTable = nil, nil
  local redraw
  local popup = colourpicker.create(page, {
    w = width,
    h = height,
    closed = function()
      redraw()
    end,
  })

  -- Builds the Labels tab: the table of the meter's header labels and a button that puts them back.
  local function buildLabels()
    local group = savedappearance.LABEL_GROUPS.meter
    local roles = { meterName = "body", meterTime = "body", meterRate = "seconds", meterTotal = "smallSeconds" }
    labelsLayer = draw.new(ui.Layer, page)
    draw.size(labelsLayer, width, height)
    rect(labelsLayer, COLOURS.panel, 0, METER_TABS_H, width, height - METER_TABS_H)
    local function changed()
      redraw()
      deps.refresh()
    end
    labelTable = labeltable.create(labelsLayer, MARGIN, METER_TABS_H, width - 2 * MARGIN, group, {
      popup = popup,
      value = function(labelID)
        return saved.appearance().labels[labelID]
      end,
      set = function(labelID, field, value, unsaved)
        if saved.setElementLabel(labelID, field, value, unsaved) then
          changed()
        end
      end,
      points = function(labelID)
        return style.ROLES[roles[labelID]] + saved.appearance().textStep
      end,
      hudRgb = function()
        return draw.COLOURS.text
      end,
      recent = saved.recentColours,
      addRecent = saved.addRecentColour,
    })
    local resetY = METER_TABS_H + labelTable.h + 12
    controls.button(labelsLayer, "Reset labels", MARGIN, resetY, 130, ADD_H, "dark", function()
      popup.close()
      saved.resetElementLabels(group)
      changed()
    end)
  end

  function redraw()
    if tab == "labels" and labelsLayer == nil then
      buildLabels()
    end
    for _, t in ipairs(tabButtons) do
      controls.showOption(t, t.id == tab)
    end
    set(settingsLayer, "hidden", tab ~= "settings")
    if labelsLayer ~= nil then
      set(labelsLayer, "hidden", tab ~= "labels")
      labelTable.show()
    end
    popup.redraw()
  end

  for i, t in ipairs(METER_TABS) do
    local x = MARGIN + (i - 1) * (METER_TAB_W + 6)
    tabButtons[i] = controls.option(page, t.label, x, 10, METER_TAB_W, OPTION_H, function()
      settings.closePopup()
      popup.close()
      tab = t.id
      redraw()
    end)
    tabButtons[i].id = t.id
  end

  local function each(name)
    return function()
      settings[name]()
      popup[name]()
    end
  end
  return {
    open = function()
      settings.open()
      redraw()
    end,
    scroll = settings.scroll,
    scrollTo = settings.scrollTo,
    follow = each("follow"),
    cancel = each("cancel"),
    destroy = each("destroy"),
    closePopup = function()
      settings.closePopup()
      popup.close()
    end,
    popupOpen = function()
      return settings.popupOpen() or popup.isOpen()
    end,
  }
end

-- The Windows page: whether RuneUI restyles the game's windows, the tint of every game window's frame and
-- background, every window's background opacity, and the windows given their own, added from a
-- src/windowpicker popup. deps.windows() is src/windowskin's windows(), read as the popup opens; see settingsPage.
function appearancepage.windows(page, width, height, deps)
  local saved = deps.saved
  return settingsPage(page, width, height, deps, function(b)
    b.heading("Window frames")
    b.checkSetting("Recolour and fade game windows", "restyleWindows")
    for _, row in ipairs({
      { "Frame colour", "windowFrameColour" },
      { "Background colour", "windowBackgroundColour" },
    }) do
      local label, field = row[1], row[2]
      b.colour(label, field, style.WINDOW_COLOURS, function(value)
        if value == "game" then
          return GAME_SWATCHES[field]
        end
        return style.colourRgb(value, style.DEFAULT_COLOURS[field])
      end)
    end

    b.heading("Background opacity")
    b.stepperSetting("All windows", "windowOpacity", 0, 100, savedappearance.OPACITY_STEP)

    local head = b.heading("Overrides")
    local addY = HEADING_H - ADD_H - 4
    local picker
    b.wheel(controls.button(head.layer, "Add window", b.rowRight - ADD_W, addY, ADD_W, ADD_H, "dark", function(_, cy)
      if not b.shows(head, addY + cy) then
        return
      end
      if picker.isOpen() then
        picker.close()
      else
        picker.open(math.max(0, math.min(b.top(head) + HEADING_H, height - PICKER_H)))
      end
    end).bg)

    -- Each window's row by name once it has had its own opacity: a stepper and a Remove button.
    local rows = {}
    local function showRow(frame, shown)
      local row = rows[frame.name]
      if row == nil and shown then
        row = b.settingRow(frame.label)
        local stepperX = b.rowRight - REMOVE_W - 12 - controls.STEPPER_W
        b.stepperOn(row, stepperX, 0, 100, savedappearance.OPACITY_STEP, function(appearance)
          return saved.windowOpacities()[frame.name] or appearance.windowOpacity
        end, function(n)
          saved.setWindowOpacity(frame.name, n)
          b.changed()
        end)
        local removeY = (ROW_H - ADD_H) // 2
        b.wheel(
          controls.button(row.layer, "Remove", b.rowRight - REMOVE_W, removeY, REMOVE_W, ADD_H, "dark", function(_, cy)
            if b.shows(row, removeY + cy) then
              saved.setWindowOpacity(frame.name, nil)
              showRow(frame, false)
              b.changed()
            end
          end).bg
        )
        rows[frame.name] = row
      end
      if row ~= nil then
        b.hideRow(row, not shown)
      end
    end
    for _, frame in ipairs(windowframes) do
      if saved.windowOpacities()[frame.name] ~= nil then
        showRow(frame, true)
      end
    end

    picker = windowpicker.create(b.layer, width - PICKER_W - 24, 0, PICKER_W, PICKER_H, {
      windows = deps.windows,
      picked = function(name)
        return saved.windowOpacities()[name] ~= nil
      end,
      toggle = function(name, ticked)
        local frame = FRAMES[name]
        saved.setWindowOpacity(name, ticked and saved.appearance().windowOpacity or nil)
        showRow(frame, ticked)
        b.changed()
      end,
    })
    b.popup(picker)
    return function() end
  end, true)
end

return appearancepage
