-- The options window's pages built as a src/options/settingspage: Damage meter, and Windows, Action bars and Hidden
-- interfaces, the game interfaces RuneUI changes.
local autohide = require("src/settings/autohide")
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labeltable = require("src/options/labeltable")
local savedappearance = require("src/settings/savedappearance")
local settingspage = require("src/options/settingspage")
local style = require("src/settings/style")
local tabs = require("src/ui/tabs")
local windowframes = require("src/data/windowframes")
local windowpicker = require("src/options/windowpicker")

local appearancepage = {}

local rect = draw.rect
local COLOURS = draw.WINDOW

-- The Action bars page's table: the Fade, Opacity and Show on hover columns' widths, right to left from
-- the row's right edge, and the width each check box centres in.
local HOVER_COL = 120
local OPACITY_COL = 136
local FADE_COL = 96
local TOGGLE_W = 72
local ACTION_BAR_NAMES = { "Main bar", "Action bar 2", "Action bar 3", "Action bar 4", "Action bar 5" }
-- What the Windows page's Game chip draws in: the game's frame and background browns.
local GAME_SWATCHES = { windowFrameColour = 0x8a7448, windowBackgroundColour = 0x3a2f1f }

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

    return function(appearance)
      local barsOff = not appearance.fadeBars
      for bar, fade in ipairs(barFades) do
        fade(barsOff or not appearance["fadeBar" .. bar])
        fadeToggles[bar](barsOff)
      end
      hoverAll(barsOff)
    end
  end)
end

-- The Hidden interfaces page: whether the game's cast bar and buff bars stay hidden while RuneUI draws its own. The
-- Nameplates page has the target panel's.
function appearancepage.hidden(page, width, height, deps, state)
  return settingspage.create(page, width, height, deps, state, function(b)
    b.checkSetting("Hide game cast bar", "hideCastBar")
    b.checkSetting("Hide game buff bars", "hideBuffBars")
    return function() end
  end)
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
      return function(appearance)
        fadeOpacity(appearance.meterOutOfCombat ~= "fade")
      end
    end)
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
    return function(appearance)
      for field, dim in pairs(dims) do
        dim(appearance[field] == "game")
      end
    end
  end)
end

return appearancepage
