-- The options window's Resource bars page: the src/options/barlist beside a src/options/barpreview of the chosen bar,
-- and under that its two tabs, src/options/barsettings and any labels it has, and the buttons that move and reset it.
local barlist = require("src/options/barlist")
local barpreview = require("src/options/barpreview")
local barsettings = require("src/options/barsettings")
local bardefs = require("src/settings/bardefs")
local colourpicker = require("src/options/colourpicker")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labeltable = require("src/options/labeltable")
local style = require("src/settings/style")
local tabs = require("src/ui/tabs")

local barspage = {}

local LIST_W = 190
local DETAIL_X = LIST_W + 14
local PREVIEW_Y = 10
local PREVIEW_H = 140
local TABS_Y = PREVIEW_Y + PREVIEW_H + 8
local TAB_W = 140
local TABS = { { id = "settings", label = "Settings" }, { id = "labels", label = "Labels" } }
local BUTTON_H = 28
local MOVE_W, RESET_W, BUTTON_GAP = 150, 120, 10
local HEAD_Y = TABS_Y + 36
local ROW_H = 34

-- The table of the labels the chosen kind of bar has, on layer in box, { x, y, w }. Returns its redraw.
local function labelsTab(layer, box, bar)
  local saved, state = bar.saved, bar.state
  local labels = bardefs.LABELS[bardefs.BY_NAME[state.bar].kind]
  return labeltable.create(layer, box.x, box.y, box.w, labels, {
    popup = bar.popup,
    saved = saved,
    changed = bar.changed,
    get = function(labelID)
      return bar.get().labels[labelID]
    end,
    set = function(...)
      return saved.setBarLabel(state.bar, ...)
    end,
    points = function(_, step)
      return style.ROLES[bardefs.BY_NAME[state.bar].role] + step
    end,
    family = function()
      return bar.get().font
    end,
    reset = function()
      saved.resetBarLabels(state.bar)
    end,
  }).show
end

-- A src/options/pageset page. state keeps the bar and tab chosen, and hand, the combat style in hand as the page last
-- opened, whose bars the list puts first and unfolds.
function barspage.create(page, width, height, deps, state)
  local saved = deps.saved
  state.bar = state.bar or "resource"
  -- The bar chosen, for the parts of the page: deps, its saved record, and what a part runs after a change.
  local bar = setmetatable({ state = state }, { __index = deps })
  function bar.get()
    return saved.bars()[state.bar]
  end
  local list, showPreview, showTab
  function bar.redraw()
    list.show()
    showPreview()
    showTab()
    bar.popup.redraw()
  end
  -- Redraws the HUD, which works out each bar's width, then the page.
  function bar.changed()
    deps.refresh()
    bar.redraw()
  end

  local detailW = width - DETAIL_X - 14
  list = barlist.create(page, LIST_W, height, bar)
  showPreview = barpreview.create(page, DETAIL_X, PREVIEW_Y, detailW, PREVIEW_H, bar, list.listed)

  local showLayer = tabs.stack(page, width, height)
  local tabBox = { x = DETAIL_X, y = TABS_Y, w = TAB_W }
  local showButtons, tabButtons = tabs.buttons(page, tabBox, TABS, state, function()
    bar.popup.close()
    bar.redraw()
  end)
  local resetX = DETAIL_X + detailW - RESET_W
  local moveX = resetX - BUTTON_GAP - MOVE_W
  controls.button(page, "Move in edit mode", moveX, TABS_Y, MOVE_W, BUTTON_H, "dark", bar.edit)
  controls.askButton(page, "Reset this bar", "Click to reset", resetX, TABS_Y, RESET_W, BUTTON_H, function()
    bar.popup.close()
    saved.resetBar(state.bar)
    if state.bar == "resource" then
      saved.resetMarkers()
    end
    bar.changed()
  end)
  local box = { x = DETAIL_X, y = HEAD_Y, w = detailW, rowH = ROW_H }
  local function buildSettings(layer)
    return barsettings.create(layer, box, bar)
  end
  local function buildLabels(layer)
    return labelsTab(layer, box, bar)
  end
  -- Draws the tab in front. Bars of a kind share their layers, but for adrenaline, which has its markers, and each
  -- ammo's stacks, which have the colours of their timers.
  function showTab()
    local def = bardefs.BY_NAME[state.bar]
    local hasLabels = #bardefs.LABELS[def.kind] > 0
    if not hasLabels then
      state.tab = "settings"
    end
    local labels = tabButtons[2]
    draw.hideAll({ labels.bg, labels.label, labels.canvas }, not hasLabels)
    showButtons()
    if state.tab == "labels" then
      showLayer("labels " .. def.kind, buildLabels)
    else
      showLayer((def.name == "resource" or def.ammo) and def.name or def.kind, buildSettings)
    end
  end

  -- Over the rest of the page.
  bar.popup = colourpicker.create(page, width, height, saved, bar.redraw)
  local popup = bar.popup

  return {
    open = function()
      local combat = deps.tracker.style()
      if combat ~= state.hand then
        state.hand, state.unfolded = combat, combat
      end
      bar.redraw()
    end,
    restyle = bar.redraw,
    closePopups = popup.close,
    popupOpen = popup.isOpen,
    follow = popup.follow,
    destroy = popup.destroy,
  }
end

return barspage
