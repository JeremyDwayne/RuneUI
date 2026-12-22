-- The options window's settings pages, each a src/options/settingspage: Style and Nameplates, with a preview drawn
-- from sample models; Damage meter; and Windows, Action bars and Hidden interfaces, the game interfaces RuneUI changes.
local autohide = require("src/settings/autohide")
local bossnames = require("src/track/bossnames")
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local labeltable = require("src/options/labeltable")
local plateView = require("src/elements/plate")
local savedappearance = require("src/settings/savedappearance")
local savedgroups = require("src/settings/savedgroups")
local settingspage = require("src/options/settingspage")
local style = require("src/settings/style")
local tabs = require("src/ui/tabs")
local windowframes = require("src/data/windowframes")
local windowpicker = require("src/options/windowpicker")

local appearancepage = {}

local rect = draw.rect
local COLOURS = draw.WINDOW

-- The width of a font choice in a row of every family.
local FONT_W = 104
-- The Action bars page's table: the Fade, Opacity and Show on hover columns' widths, right to left from
-- the row's right edge, and the width each check box centres in.
local HOVER_COL = 120
local OPACITY_COL = 136
local FADE_COL = 96
local TOGGLE_W = 72
local ACTION_BAR_NAMES = { "Main bar", "Action bar 2", "Action bar 3", "Action bar 4", "Action bar 5" }
-- What the Windows page's Game chip draws in: the game's frame and background browns.
local GAME_SWATCHES = { windowFrameColour = 0x8a7448, windowBackgroundColour = 0x3a2f1f }

-- Sample models the preview draws: tiles with keybinds on light and dark icons, one cooling with its buff running,
-- one in the global cooldown and one queued, an aura with its timer, and the two unit frames.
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
  { name = "Aviansie", tier = "enemy", x = 260, y = 130 },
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
local SHOW_ALL_W = 120
local REMOVE_W = 90
local PICKER_W = 360
local PICKER_H = 330
local RESET_W = 160
-- How far down a heading's row its button sits.
local HEAD_BUTTON_Y = settingspage.HEADING_H - settingspage.BUTTON_H - 4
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

-- The Style page.
function appearancepage.create(page, width, height, deps, state)
  local view = deps.view
  return settingspage.create(page, width, height, deps, state, function(b)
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
      { "Player colour", "playerColour", "playerHealthColour" },
      { "Target colour", "targetColour", "targetHealthColour" },
      { "Prayer colour", "prayerColour" },
    }) do
      b.colour(row[1], row[2], style.BAR_COLOURS, function(value)
        return style.barRgb(row[2], value, deps.tracker.style())
      end, row[3])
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
    b.button(b.heading("Labels"), "Reset labels", RESET_W, function()
      deps.saved.resetElementLabels(frameLabels)
      b.changed()
    end, HEAD_BUTTON_Y)
    b.labels(frameLabels, function(labelID)
      return labelID == "playerPrayer" and "small" or "body"
    end)

    -- Every highlight's colour and border, set once for the whole HUD.
    b.button(b.heading("Highlights"), "Reset highlights", RESET_W, function()
      for _, field in ipairs(savedappearance.HIGHLIGHTS) do
        deps.saved.setAppearance(field, nil)
      end
      b.changed()
    end, HEAD_BUTTON_Y)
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
      draw.pos(target.layer, PREVIEW_X + player.bounds.w + PREVIEW_GAP, framesY)
    end
  end)
end

-- The Nameplates page: whether names show over players and over attackable NPCs, whether bosses show short names,
-- and the names' font, size, edge and colours, with a sample of each colour in the preview.
function appearancepage.nameplates(page, width, height, deps, state)
  return settingspage.create(page, width, height, deps, state, function(b)
    local views = {}
    for i in ipairs(SAMPLE_PLATES) do
      views[i] = plateView.create(b.preview)
    end

    b.heading("Names")
    b.checkSetting("Names over players' heads", "nameplates")
    b.checkSetting("Names over enemies", "enemyNames")
    b.checkSetting("Short boss names", "shortBossNames")
    -- The enemies hidden from the right click menu, all shown again by the button.
    local showAll = b.button(b.settingRow("Hidden enemies"), "", SHOW_ALL_W, function()
      deps.saved.showNpcs()
      b.changed()
    end)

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
    plateColour("Other enemies", "plateEnemyColour")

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
-- what opacity, and shows at full on hover.
function appearancepage.actionBars(page, width, height, deps, state)
  return settingspage.create(page, width, height, deps, state, function(b)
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
-- draws its own.
function appearancepage.hidden(page, width, height, deps, state)
  return settingspage.create(page, width, height, deps, state, function(b)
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

-- The Damage meter page: two tabs, Settings, with whether the meter shows, its rate, whether it lists abilities, how
-- it shows while the HUD is in its out of combat state with the opacity it fades to, and a button that runs
-- deps.history to open the fight history, and Labels, with the table of its header's labels.
function appearancepage.meter(page, width, height, deps, state)
  local saved = deps.saved
  -- The Settings tab's src/options/settingspage once built.
  local settings = nil
  local redraw
  local popup = colourpicker.create(page, width, height, saved, function()
    redraw()
  end)

  local function closePopups()
    if settings ~= nil then
      settings.closePopups()
    end
    popup.close()
  end

  local BUILD = {}

  function BUILD.settings(parent)
    local layer = draw.new(ui.Layer, parent)
    draw.pos(layer, 0, METER_TABS_H)
    draw.size(layer, width, height - METER_TABS_H)
    settings = settingspage.create(layer, width, height - METER_TABS_H, deps, state, function(b)
      b.checkSetting("Show the damage meter", "meter")
      b.choiceSetting("Rate", style.METER_RATES, "meterRate", 80)
      b.checkSetting("Show abilities", "meterAbilities")
      b.choiceSetting("Out of combat", autohide.MODES, "meterOutOfCombat", 90)
      local opacity = savedappearance.HUD_OPACITY
      local fadeOpacity =
        b.stepperSetting("Faded opacity %", "meterOpacity", opacity.min, opacity.max, savedappearance.OPACITY_STEP)
      b.button(b.settingRow("Saved boss fights"), "Fight history", SHOW_ALL_W, deps.history)
      return function(_, appearance)
        fadeOpacity.fade(appearance.meterOutOfCombat ~= "fade")
      end
    end, true)
    return settings.open
  end

  function BUILD.labels(parent)
    local group = savedappearance.LABEL_GROUPS.meter
    local roles = { meterName = "body", meterTime = "body", meterRate = "seconds", meterTotal = "smallSeconds" }
    rect(parent, COLOURS.panel, 0, METER_TABS_H, width, height - METER_TABS_H)
    return labeltable.create(parent, settingspage.MARGIN, METER_TABS_H, width - 2 * settingspage.MARGIN, group, {
      popup = popup,
      saved = saved,
      changed = function()
        redraw()
        deps.refresh()
      end,
      get = function(labelID)
        return saved.appearance().labels[labelID]
      end,
      set = saved.setElementLabel,
      points = function(labelID, step)
        return style.ROLES[roles[labelID]] + step
      end,
      hudRgb = function()
        return draw.COLOURS.text
      end,
      reset = function()
        saved.resetElementLabels(group)
      end,
    }).show
  end

  local showLayer = tabs.stack(page, width, height)
  local showButtons = tabs.buttons(
    page,
    { x = settingspage.MARGIN, y = 10, w = METER_TAB_W },
    METER_TABS,
    state,
    function()
      closePopups()
      redraw()
    end
  )

  function redraw()
    showButtons()
    showLayer(state.tab, BUILD[state.tab])
    popup.redraw()
  end

  local function each(name)
    return function()
      if settings ~= nil then
        settings[name]()
      end
      popup[name]()
    end
  end
  return {
    open = redraw,
    follow = each("follow"),
    close = each("close"),
    destroy = each("destroy"),
    closePopups = closePopups,
    popupOpen = function()
      return settings ~= nil and settings.popupOpen() or popup.isOpen()
    end,
  }
end

-- The Windows page: whether RuneUI restyles the game's windows, the tint of every game window's frame and
-- background, every window's background opacity, and the windows given their own, added from a
-- src/options/windowpicker popup. deps.windows() is src/game/windowskin's windows(), read as the popup opens.
function appearancepage.windows(page, width, height, deps, state)
  local saved = deps.saved
  return settingspage.create(page, width, height, deps, state, function(b)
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
    local picker
    b.button(head, "Add window", ADD_W, function()
      if picker.isOpen() then
        picker.close()
      else
        picker.open(clamp(b.top(head) + settingspage.HEADING_H, 0, height - PICKER_H))
      end
    end, HEAD_BUTTON_Y)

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
        b.button(row, "Remove", REMOVE_W, function()
          saved.setWindowOpacity(frame.name, nil)
          showRow(frame, false)
          b.changed()
        end)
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
