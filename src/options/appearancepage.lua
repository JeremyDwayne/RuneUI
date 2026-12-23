-- The options window's pages built as a src/options/settingspage: Nameplates, with a preview drawn from sample names;
-- Damage meter; and Windows, Action bars and Hidden interfaces, the game interfaces RuneUI changes.
local autohide = require("src/settings/autohide")
local bossnames = require("src/track/bossnames")
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local frames = require("src/track/frames")
local labels = require("src/settings/labels")
local labeltable = require("src/options/labeltable")
local plateView = require("src/elements/plate")
local savedappearance = require("src/settings/savedappearance")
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

-- The Nameplates preview's names, each with the plates colour it takes and the bottom centre it stands at.
local SAMPLE_PLATES = {
  { name = "Mirelle", tier = "name", x = 140, y = 70 },
  { name = "Rasial, the First Necromancer", tier = "boss", x = 380, y = 70 },
  { name = "Aviansie", tier = "enemy", x = 260, y = 130 },
}
-- The Windows page's Add window and Remove buttons, and its popup's size; the popup opens under the Overrides
-- heading.
local ADD_W = 120
local SHOW_ALL_W = 120
local REMOVE_W = 90
local PICKER_W = 360
local PICKER_H = 330
-- How far down a heading's row its button sits.
local HEAD_BUTTON_Y = settingspage.HEADING_H - settingspage.BUTTON_H - 4
-- Every window frame by name.
local FRAMES = {}
for _, frame in ipairs(windowframes) do
  FRAMES[frame.name] = frame
end

-- How the player docks the game's target panel, which the target's nameplate shows in place of.
local DOCK_STEPS = {
  "RuneUI's nameplate shows over your target only while this panel is docked there. To dock it:",
  "1. Untick Hide default target panel and attack an enemy.",
  "2. Right click the padlock on the game's target panel and pick Dock Combat Target.",
  "3. Tick Hide default target panel again.",
}

-- The Nameplates page: whether names show over players and over attackable NPCs, whether bosses show short names,
-- whether the target gets a nameplate in place of the game's panel, what health it shows and where its debuffs go, and
-- the names' font, size, edge and colours, with a sample of each colour in the preview. deps.targetDocked() says
-- whether the player has that panel docked to the target.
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

    b.heading("Target")
    b.checkSetting("Target nameplate", "targetPlate")
    b.checkSetting("Hide default target panel", "hideTargetPanel")
    local dockStatus = b.statusRow("Game's target panel")
    local dockSteps = b.noteRow(DOCK_STEPS)
    -- Whether the panel was docked as last shown.
    local docked = nil
    local function showDock()
      local now = deps.targetDocked() ~= false
      if now ~= docked then
        docked = now
        dockStatus(now and "Docked to the target" or "Undocked")
        b.hideRow(dockSteps, now)
      end
    end
    b.choiceSetting("Lifepoints text", frames.PLATE_LIFEPOINTS, "targetPlateHealth", FONT_W)
    b.choiceSetting("Debuffs side", savedappearance.PLATE_SIDES, "targetPlateSide", FONT_W)
    b.choiceSetting("Debuffs align", labels.ALIGNS, "targetPlateAlign", FONT_W)
    local per = savedappearance.PLATE_PER
    b.stepperSetting("Debuffs per row", "targetPlatePer", per.min, per.max)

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

    local function drawPreview(look)
      local count = deps.saved.hiddenNpcCount()
      draw.set(showAll.label, "content", count > 0 and "Show " .. count .. " hidden" or "None hidden")
      for i, sample in ipairs(SAMPLE_PLATES) do
        views[i].setLook(look.plates)
        local name = look.plates.shortNames and bossnames.short(sample.name) or sample.name
        views[i].show(name, look.plates[sample.tier])
        views[i].place(sample.x, sample.y)
      end
      showDock()
    end
    return drawPreview, showDock
  end)
end

-- The Action bars page: a switch over every action bar's fading and one for a hover showing them all, then whether each
-- game action bar fades, to what opacity, and shows at full on hover.
function appearancepage.actionBars(page, width, height, deps, state)
  return settingspage.create(page, width, height, deps, state, function(b)
    b.checkSetting("Fade action bars", "fadeBars")
    local hoverAll = b.checkSetting("Hover shows all bars", "hoverAllBars")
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

-- The Hidden interfaces page: whether the game's cast bar and buff bars stay hidden while RuneUI draws its own. The
-- Nameplates page has the target panel's.
function appearancepage.hidden(page, width, height, deps, state)
  return settingspage.create(page, width, height, deps, state, function(b)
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
        fadeOpacity(appearance.meterOutOfCombat ~= "fade")
      end
    end, true)
    return settings.open
  end

  function BUILD.labels(parent)
    rect(parent, COLOURS.panel, 0, METER_TABS_H, width, height - METER_TABS_H)
    local w = width - 2 * settingspage.MARGIN
    return labeltable.element(parent, settingspage.MARGIN, METER_TABS_H, w, savedappearance.LABEL_GROUPS.meter, {
      popup = popup,
      saved = saved,
      changed = function()
        redraw()
        deps.refresh()
      end,
      roles = { meterRate = "seconds", meterTotal = "smallSeconds" },
      hudRgb = function()
        return draw.COLOURS.text
      end,
    })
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

-- The Windows page: whether RuneUI restyles the game's windows, the colour and brightness of every game window's frame
-- and background, every window's background opacity, and the windows given their own, added from a
-- src/options/windowpicker popup. deps.windows() is src/game/windowskin's windows(), read as the popup opens.
function appearancepage.windows(page, width, height, deps, state)
  local saved = deps.saved
  return settingspage.create(page, width, height, deps, state, function(b)
    b.heading("Window frames")
    b.checkSetting("Recolour and fade game windows", "restyleWindows")
    -- What dims each brightness while its colour is Game, by the colour's field.
    local dims = {}
    for _, part in ipairs({ "Frame", "Background" }) do
      local field = "window" .. part .. "Colour"
      b.colour(part .. " colour", field, style.WINDOW_COLOURS, function(value)
        return style.windowRgb(field, value, deps.tracker.style()) or GAME_SWATCHES[field]
      end)
      local brightness = "window" .. part .. "Brightness"
      dims[field] = b.stepperSetting(part .. " brightness %", brightness, 0, 100, savedappearance.OPACITY_STEP)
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
    return function(_, appearance)
      for field, dim in pairs(dims) do
        dim(appearance[field] == "game")
      end
    end
  end, true)
end

return appearancepage
