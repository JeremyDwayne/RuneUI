-- The options window's settings pages: Style and Bars, each with a preview strip of HUD elements, drawn by
-- src/view from sample models over a Dark or Light backdrop, fixed above its settings: Text, Unit frames,
-- Players and Out of combat on Style, the adrenaline bar and the cast bar on Bars. Windows, Action bars and
-- Hidden interfaces are plain pages of the game interfaces RuneUI changes. Choices are the game's radio groups,
-- switches its check boxes and numbers steppers of game buttons. The settings scroll by pixels
-- inside a clipping layer, moved by the wheel and a scrollbar. Rows wholly out of view hide, a text field
-- reaching past the layer's edge shows no text, and a click on a hit area of RuneUI's own lands only where its
-- row shows. Every change saves, then redraws the preview and the HUD.
local autohide = require("src/autohide")
local colourpicker = require("src/colourpicker")
local controls = require("src/controls")
local draw = require("src/draw")
local frames = require("src/frames")
local scrollbar = require("src/scrollbar")
local savedappearance = require("src/savedappearance")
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
-- Colour rows: two lines of swatches and the hex field, and a src/colourpicker under them while Custom is open.
local SWATCH_W = 84
local SWATCH_GAP = 4
local HEX_W = 86
local HEX_H = 24
local COLOUR_ROW_H = 10 + 2 * OPTION_H + 8 + 10
local PICKER_SPACE = 12

-- Sample models the preview draws: tiles with keybinds on light and dark icons, one cooling, an aura with its
-- timer, and the two unit frames.
local SAMPLE_TILES = {
  {
    key = "A",
    name = "Living Death",
    initials = "LD",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_LIVING_DEATH,
    keybind = "T",
    ready = true,
  },
  {
    key = "B",
    name = "Death Skulls",
    initials = "DS",
    icon = id.Sprite.COMBAT_ABILITY_ICON_NECROMANCY_DEATH_SKULLS,
    keybind = "R",
    ready = true,
  },
  {
    key = "C",
    name = "Split Soul",
    initials = "SS",
    icon = id.Sprite.SPELL_ICON_NECROMANCY_SPLIT_SOUL,
    keybind = "V",
    remaining = 12,
    ready = false,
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
  },
}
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
local TILE_SIZE = 36
local PREVIEW_X = 20
local PREVIEW_Y = 14
local PREVIEW_GAP = 6
-- The Bars preview: adrenaline at 89% with two souls and six necrosis stacks, a familiar short of full
-- lifepoints and special move points, and a channel two ticks from its end with two hits ahead.
local SAMPLE_ADRENALINE = {
  adrenaline = 890,
  style = "necromancy",
  spenders = { COMBATV2_BUFF_NECROMANCY_RESIDUAL_SOUL_STACKS = 2, COMBATV2_BUFF_NECROMANCY_NECROSIS_STACKS = 6 },
  familiar = { life = 9500, lifeMax = 11000, points = 44 },
}
local SAMPLE_CAST = {
  start = 1,
  name = "Greater Concentrated Blast",
  icon = id.Sprite.COMBAT_ABILITY_ICON_MAGIC_CONCENTRATED_GREATER,
  style = "magic",
  duration = 3.6,
  ticksLeft = 2,
  hits = { 0, 1.2, 2.4 },
}

local TEXTURES = {
  { id = "flat", label = "Flat" },
  { id = "vertical", label = "Vertical" },
  { id = "horizontal", label = "Horizontal" },
}
local WIDTH_FROM = { { id = false, label = "Own width" }, { id = true, label = "Same as adrenaline" } }
local MATCH_HUD = { id = "hud", label = "Match HUD" }
local MATCH_W = 90
-- The Windows page's Add window and Remove buttons, and its popup's size; the popup opens under the Overrides
-- heading.
local ADD_W = 120
local ADD_H = 28
local REMOVE_W = 90
local PICKER_W = 360
local PICKER_H = 330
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
-- stepperSetting bound to an appearance field, a stepperRow bound to value and save callbacks, a colour row and a
-- columns row of headings; and controls added to a row: checkSettingOn for a field, checkOn and stepperOn for
-- callbacks. choose saves a field, changed redraws after a save outside the appearance, and rowRight is the right edge
-- controls end at. hideRow(row, hidden) takes a row out of the stack or puts it back, relayout stacks rows added after
-- the page built, shows(row, y) says whether a click at y in row lands where it shows, top(row) is where row's top
-- shows on the page, wheel(c) scrolls by the wheel over c, and popup(p) puts p, { close, isOpen, follow, cancel,
-- destroy } built on b.layer, the page, under the page's Esc, frame and close. Returns { open, choiceRow, checkRow,
-- follow, cancel, destroy, closePopup, popupOpen }: open redraws the page from settings, choiceRow(parent, x, y, w,
-- label, choices, field, optionW) builds a row of choices and checkRow(parent, x, y, w, label, field) a row with a
-- check box on another page, such as the Buffs page's Display tab, follow runs every frame to move a held
-- scrollbar thumb, cancel ends one, and destroy frees what the scrollbars built on the screen layer.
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

  -- Saves value to the appearance field and redraws, unless the field already holds it.
  local function choose(field, value)
    if value == saved.appearance()[field] then
      return
    end
    saved.setAppearance(field, value)
    redraw()
    deps.refresh()
  end

  -- A row's background, which takes clicks, and its label on parent at x, y, w wide and h tall, ROW_H when nil.
  -- Returns the background.
  local function rowBox(parent, x, y, w, label, shade, h)
    local bg = hitArea(rect(parent, shade and COLOURS.rowAlt or COLOURS.row, x, y, w, h or ROW_H))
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

  local function choiceRow(parent, x, y, w, label, choices, field, optionW)
    rowBox(parent, x, y, w, label, false)
    return options(parent, x + w - 12, y, choices, field, optionW)
  end

  local function checkRow(parent, x, y, w, label, field)
    rowBox(parent, x, y, w, label, false)
    return checkBox(parent, x + w - 12 - CHECK, y, CHECK, field)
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

  -- A settings row with its label, h tall or ROW_H; its background, row.bg, takes the wheel.
  local function settingRow(label, h)
    local row = addRow(h or ROW_H)
    row.bg = rowBox(row.layer, MARGIN, 0, rowW, label, shade, h)
    wheel(row.bg)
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

  -- Each colour row's redraw, given the appearance.
  local colourRows = {}

  -- A colour row choosing field: a swatch per preset, { id, label }, in presetRgb(id), Custom, and a hex field
  -- taking "#RRGGBB". shownRgb(look) is the colour the field draws in. Custom opens a shade square and hue strip
  -- under them, built on first open.
  local function colourRow(label, field, presets, presetRgb, shownRgb)
    local row = settingRow(label, COLOUR_ROW_H)
    local function allowed(y)
      return shows(row, y)
    end
    local lineY = { 10, 10 + OPTION_H + 8 }
    -- Each preset's swatch draws on one canvas: its colour, its name in white with a black edge, and a white
    -- ring when chosen. A transparent hit area over each takes its clicks.
    local canvas = draw.new(ui.Canvas, row.layer)
    draw.pos(canvas, 0, 0)
    draw.size(canvas, rowRight + 2, lineY[2] + OPTION_H + 2)
    local swatches = {}
    local perLine = 5
    for i, preset in ipairs(presets) do
      local line = (i - 1) // perLine + 1
      local slot = (i - 1) % perLine
      local sw = {
        id = preset.id,
        label = preset.label,
        x = rowRight - perLine * (SWATCH_W + SWATCH_GAP) + SWATCH_GAP + slot * (SWATCH_W + SWATCH_GAP),
        y = lineY[line],
      }
      sw.bg = hitArea(rect(row.layer, COLOURS.border, sw.x, sw.y, SWATCH_W, OPTION_H))
      set(sw.bg, "alpha", 0)
      on(sw.bg, "ONCLICK", function(_, _, cy)
        if allowed(sw.y + cy) then
          choose(field, preset.id)
        end
      end)
      wheel(sw.bg)
      swatches[i] = sw
    end
    -- The chosen preset and swatch colours last drawn, so a redraw that changes neither writes nothing.
    local drawn = nil
    local function drawSwatches(chosen)
      local key = tostring(chosen)
      for _, sw in ipairs(swatches) do
        key = key .. ":" .. presetRgb(sw.id)
      end
      if key == drawn then
        return
      end
      drawn = key
      canvas:Clear()
      for _, sw in ipairs(swatches) do
        if sw.id == chosen then
          canvas:AddRectangle(sw.x - 2, sw.y - 2, SWATCH_W + 4, OPTION_H + 4, draw.opaque(COLOURS.ring))
        end
        canvas:AddRectangle(sw.x, sw.y, SWATCH_W, OPTION_H, draw.opaque(presetRgb(sw.id)))
        draw.addEdgedText(canvas, sw.x, sw.y, SWATCH_W, OPTION_H, sw.label, FONTS.small, 0xffffff, COLOURS.border)
      end
    end
    local customX = rowRight - 2 * (SWATCH_W + SWATCH_GAP) + SWATCH_GAP
    local hexX = rowRight - HEX_W
    local hexY = lineY[2] + (OPTION_H - HEX_H) // 2
    local hex = controls.inputField(row.layer, hexX, hexY, HEX_W, HEX_H, 7)
    wheel(hex)
    local hexClipped = false
    row.fields[#row.fields + 1] = {
      y = hexY,
      h = HEX_H,
      clip = function(clipped)
        local rgb = colourRows[field] and colourRows[field].rgb
        if clipped ~= hexClipped and rgb ~= nil then
          hex.content = clipped and "" or style.formatHex(rgb)
        end
        hexClipped = clipped
      end,
    }
    -- The field also reports its contents on Enter, Esc and focus loss, so an unchanged colour is skipped.
    on(hex, "ONCONTENTCHANGED", function(_, _, contents)
      local rgb = style.parseHex(contents)
      if rgb ~= nil then
        choose(field, rgb)
      end
    end)

    local open = false
    local picker = colourpicker.create(row.layer, rowRight - colourpicker.W, COLOUR_ROW_H, {
      allowed = allowed,
      wheel = wheel,
      choose = function(rgb)
        choose(field, rgb)
      end,
    })

    local custom = controls.option(row.layer, "Custom", customX, lineY[2], SWATCH_W, OPTION_H, function(_, y)
      if not allowed(lineY[2] + y) then
        return
      end
      open = not open
      if open then
        picker.show(colourRows[field].rgb)
      else
        picker.hide()
      end
      row.h = COLOUR_ROW_H + (open and colourpicker.H + PICKER_SPACE or 0)
      draw.size(row.bg, rowW, row.h)
      relayout()
    end)
    wheel(custom.bg)

    colourRows[field] = {
      draw = function(look, appearance)
        local rgb = shownRgb(look)
        colourRows[field].rgb = rgb
        local chosen = appearance[field]
        drawSwatches(chosen)
        controls.showOption(custom, type(chosen) == "number")
        if not hexClipped and style.parseHex(hex.content) ~= rgb then
          hex.content = style.formatHex(rgb)
        end
        if open then
          picker.show(rgb)
        end
      end,
    }
  end

  local popup = nil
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
    choose = choose,
    relayout = relayout,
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
      popup = p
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
    for _, row in pairs(colourRows) do
      row.draw(look, appearance)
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
    choiceRow = choiceRow,
    checkRow = checkRow,
    follow = function()
      bar.follow()
      if popup ~= nil then
        popup.follow()
      end
    end,
    cancel = function()
      bar.cancel()
      if popup ~= nil then
        popup.cancel()
      end
    end,
    destroy = function()
      bar.destroy()
      if popup ~= nil then
        popup.destroy()
      end
    end,
    closePopup = function()
      if popup ~= nil then
        popup.close()
      end
    end,
    popupOpen = function()
      return popup ~= nil and popup.isOpen()
    end,
  }
end

-- The Style page; see settingsPage.
function appearancepage.create(page, width, height, deps)
  local view = deps.view
  return settingsPage(page, width, height, deps, function(b)
    local tiles = view.cooldownGroup(b.preview, deps.tooltip)
    tiles.configure({ size = TILE_SIZE, perRow = #SAMPLE_TILES, grow = "down" })
    local aura = view.auraRow(b.preview, view.AURA_STYLES.combatBuffs, deps.tooltip, deps.auraInfo)
    local player = view.playerFrame(b.preview)
    local target = view.targetFrame(b.preview)
    local elements = { tiles, aura, player, target }

    b.heading("Text")
    b.choiceSetting("Font", style.FAMILIES, "font", 130)
    b.stepperRow("Text size", savedappearance.TEXT_SIZE.min, savedappearance.TEXT_SIZE.max, function(appearance)
      return style.ROLES.body + appearance.textStep
    end, function(n)
      b.choose("textStep", n - style.ROLES.body)
    end)
    b.choiceSetting("Text edge", style.EDGES, "edge", 150)
    b.choiceSetting("Text colour", style.TEXT_COLOURS, "textColour", 130)

    b.heading("Unit frames")
    for _, frame in ipairs({ "player", "target" }) do
      local function presetRgb(presetID)
        if presetID == "runeui" then
          return style.FRAME_COLOURS[frame]
        end
        if presetID == "equipped" then
          return style.STYLE_COLOURS[deps.tracker.style()] or style.FRAME_COLOURS[frame]
        end
        return style.find(style.PRESETS, presetID).rgb
      end
      b.colour(
        frame == "player" and "Player colour" or "Target colour",
        frame .. "Colour",
        style.PRESETS,
        presetRgb,
        function(look)
          return look[frame]
        end
      )
    end
    b.choiceSetting("Bar texture", TEXTURES, "texture", 120)
    b.choiceSetting("Frame border", style.BORDERS, "border", 120)
    b.choiceSetting("Lifepoints text", frames.LIFEPOINTS, "lifepoints", 140)
    b.stepperSetting("Frame width", "frameWidth", savedappearance.FRAME_WIDTH.min, savedappearance.FRAME_WIDTH.max)
    b.stepperSetting("Frame height", "frameHeight", savedappearance.FRAME_HEIGHT.min, savedappearance.FRAME_HEIGHT.max)

    b.heading("Players")
    b.checkSetting("Names over players' heads", "nameplates")

    b.heading("Out of combat")
    b.choiceSetting("HUD out of combat", autohide.MODES, "outOfCombat", 90)
    local opacity = savedappearance.HUD_OPACITY
    local fadeOpacity =
      b.stepperSetting("Faded opacity %", "outOfCombatOpacity", opacity.min, opacity.max, savedappearance.OPACITY_STEP)
    local fadeWithTarget = b.checkSetting("Show while you have a target", "showWithTarget")

    return function(look, appearance)
      fadeOpacity.fade(appearance.outOfCombat ~= "fade")
      fadeWithTarget(appearance.outOfCombat == "show")
      view.setLook(elements, look)
      tiles.update(SAMPLE_TILES, 0)
      aura.update(SAMPLE_AURAS, false)
      player.update(frames.player(SAMPLE_PLAYER, appearance.lifepoints))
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

-- The Bars page: the adrenaline bar's markers and size, where the spender rows sit, which familiar bars show,
-- and the cast bar's width,
-- height, colour, font and text size; see settingsPage.
function appearancepage.bars(page, width, height, deps)
  local view = deps.view
  local saved = deps.saved
  return settingsPage(page, width, height, deps, function(b)
    local resource = view.resourceBar(b.preview)
    local cast = view.castBar(b.preview)

    b.heading("Adrenaline bar")
    for _, marker in ipairs({
      { id = "threshold", label = "Threshold marker" },
      { id = "ultimate", label = "Ultimate marker" },
    }) do
      b.stepperRow(marker.label, 0, 100, function()
        return saved.markers()[marker.id]
      end, function(n)
        if n == saved.markers()[marker.id] then
          return
        end
        saved.setMarker(marker.id, n)
        b.changed()
      end)
    end
    b.stepperSetting("Bar width", "barWidth", savedappearance.BAR_WIDTH.min, savedappearance.BAR_WIDTH.max)
    b.stepperSetting("Bar height", "barHeight", savedappearance.BAR_HEIGHT.min, savedappearance.BAR_HEIGHT.max)
    b.choiceSetting("Spenders", style.SPENDER_PLACES, "spenders", 150)

    b.heading("Familiar")
    b.checkSetting("Lifepoints bar", "familiarLife")
    b.checkSetting("Special move points bar", "familiarPoints")

    b.heading("Cast bar")
    b.choiceSetting("Width from", WIDTH_FROM, "castMatchWidth", 180)
    local widthRow =
      b.stepperSetting("Width", "castWidth", savedappearance.CAST_WIDTH.min, savedappearance.CAST_WIDTH.max)
    b.stepperSetting("Height", "castHeight", savedappearance.CAST_HEIGHT.min, savedappearance.CAST_HEIGHT.max)
    local function presetRgb(presetID)
      if presetID == "ability" then
        return style.STYLE_COLOURS[deps.tracker.style()] or style.CAST_COLOUR
      end
      return style.find(style.CAST_PRESETS, presetID).rgb
    end
    b.colour("Colour", "castColour", style.CAST_PRESETS, presetRgb, function(look)
      return look.castColour or presetRgb("ability")
    end)
    local fontChoices = { MATCH_HUD }
    for _, family in ipairs(style.FAMILIES) do
      fontChoices[#fontChoices + 1] = family
    end
    b.choiceSetting("Font", fontChoices, "castFont", 118)
    local textSize = savedappearance.TEXT_SIZE
    local size = b.stepperRow("Text size", textSize.min, textSize.max, function(appearance)
      return appearance.castTextSize == "hud" and style.ROLES.body + appearance.textStep or appearance.castTextSize
    end, function(n)
      b.choose("castTextSize", n)
    end)
    local matchX = b.rowRight - controls.STEPPER_W - 16 - CHECK
    b.checkOn(size, matchX, function(appearance)
      return appearance.castTextSize == "hud"
    end, function(ticked)
      b.choose("castTextSize", ticked and "hud" or style.ROLES.body + saved.appearance().textStep)
    end)
    set(
      text(size.layer, FONTS.body, ui.AlignMode.TOPLEFT, matchX - MATCH_W, 0, MATCH_W, ROW_H),
      "content",
      MATCH_HUD.label
    )

    return function(look, appearance)
      widthRow.fade(appearance.castMatchWidth)
      size.fade(appearance.castTextSize == "hud")
      view.setLook({ resource, cast }, look)
      resource.update(frames.resource(SAMPLE_ADRENALINE, saved.markers()))
      cast.update(SAMPLE_CAST)
      draw.pos(resource.layer, PREVIEW_X, PREVIEW_Y - resource.bounds.y)
      draw.pos(cast.layer, PREVIEW_X, PREVIEW_Y + resource.bounds.h + PREVIEW_GAP)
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

-- The Windows page: whether RuneUI restyles the game's windows, the tint of every game window's frame and
-- background, every window's background opacity, and the windows given their own, added from a
-- src/windowpicker popup. deps.windows() is src/windowskin's windows(), read as the popup opens; see settingsPage.
function appearancepage.windows(page, width, height, deps)
  local saved = deps.saved
  return settingsPage(page, width, height, deps, function(b)
    b.heading("Window frames")
    b.checkSetting("Recolour and fade game windows", "restyleWindows")
    for _, row in ipairs({
      { "Frame colour", "windowFrameColour", style.WINDOW_FRAME_PRESETS },
      { "Background colour", "windowBackgroundColour", style.WINDOW_BACKGROUND_PRESETS },
    }) do
      local label, field, presets = row[1], row[2], row[3]
      b.colour(label, field, presets, function(presetID)
        local preset = style.find(presets, presetID)
        return preset.rgb or preset.swatch
      end, function()
        return style.windowTint(presets, saved.appearance()[field])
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
