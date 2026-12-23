-- Display, Missing or running out, and Labels, under the Buffs page's icons. Display sets whether the tab's chosen HUD
-- aura row shows as icons or src/settings/timerbars bars, and on the first tab whether icons have a bar under them. The
-- one under it sets how the row's icons say they are missing or running out, and Labels the row's labels, or those of
-- the icon chosen.
local alerts = require("src/settings/alerts")
local bufftabs = require("src/options/bufftabs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local labels = require("src/settings/labels")
local labeltable = require("src/options/labeltable")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")
local timerform = require("src/options/timerform")
local util = require("src/lib/util")

local buffsections = {}

-- The buttons that pick an aura row: where they start right of Display's heading, and each one's size.
local PICK_X = 90
local PICK_W = 140
local PICK_H = 28
local ROW_H = 38
-- What the appearance's auraBars picks from.
local BUFF_ICONS = { { id = false, label = "Plain" }, { id = true, label = "With bars" } }
-- The characters of an icon's name its button has room for.
local PICK_CHARS = 16

local function named(parent, label, x, y, w)
  local t = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, y, w, 22)
  draw.set(t, "content", label)
  return t
end

local function heading(parent, label, x, y)
  draw.set(named(parent, label, x, y, PICK_X), "rgb", draw.WINDOW.accent)
end

-- A PICK_W wide button at x on section's heading line that runs onPick() and draws the page again.
local function pickButton(tab, section, label, x, frames, onPick)
  local option = controls.option(section.layer, label, x, 0, PICK_W, PICK_H, function(_, cy)
    if tab.scroll.inView(section.y + cy) then
      tab.popup.close()
      onPick()
      tab.redraw()
    end
  end, frames)
  tab.scroll.wheel(option.bg)
  return option
end

-- The label table of the row chosen, whose labels a custom group keeps itself, or of the icon chosen, picked by two
-- buttons that show while there is one. Returns its redraw, which takes that icon's src/options/bufficons tile or nil.
local function labelsSection(tab, x, w)
  local saved, state = tab.saved, tab.state
  local section = tab.scroll.section()
  heading(section.layer, "Labels", x, 5)
  local frames, picks = controls.optionGroup(section.layer), {}
  for i, alone in ipairs({ false, true }) do
    picks[i] = pickButton(tab, section, "Whole row", x + PICK_X + (i - 1) * (PICK_W + 6), frames, function()
      state.alone = alone
    end)
  end
  -- The icon chosen, and the one whose labels the table edits, nil for the row's.
  local chosen = nil
  local function icon()
    return state.alone and chosen or nil
  end
  local rows = labeltable.create(section.layer, x, PICK_H + 10, w, tileicon.AURA_LABELS, {
    icon = true,
    popup = section.popup,
    saved = saved,
    changed = tab.changed,
    get = function(id)
      return icon() and tab.label(chosen, id) or tab.rowLabel(state.row, id)
    end,
    set = function(id, ...)
      if icon() then
        return tab.setLabel(chosen, id, ...)
      end
      if saved.buffGroup(state.row) then
        return saved.setBuffGroupLabel(state.row, id, ...)
      end
      return saved.setElementLabel(state.row .. id, ...)
    end,
    points = function(id, step)
      if id == "Time" then
        local row = icon() and tab.rowOf(chosen) or state.row
        return labels.timePoints({ size = "hud" }, { step = step }, tab.iconSize(row))
      end
      return style.ROLES.small + step
    end,
    reset = function()
      if icon() then
        saved.setAuraIcon(chosen.sprite, "labels", nil)
      elseif saved.buffGroup(state.row) then
        saved.resetBuffGroupLabels(state.row)
      else
        saved.resetElementLabels(savedappearance.LABEL_GROUPS[state.row])
      end
    end,
  }, section.view)
  section.h = PICK_H + 10 + rows.h
  return function(t)
    chosen = t
    draw.set(frames.canvas, "hidden", t == nil)
    for i, option in ipairs(picks) do
      draw.hideAll({ option.bg, option.label }, t == nil)
      controls.showOption(option, (i == 2) == (state.alone == true))
    end
    if t ~= nil then
      draw.set(picks[2].label, "content", util.cut(tab.info(t.sprite).name or "This icon", PICK_CHARS))
    end
    rows.show()
  end
end

-- The first tab's Buff icons dropdown, on a layer of its own over parent, w wide, beside Show as in box. Returns {
-- layer, show }.
local function iconStyle(tab, section, w, box)
  local layer = draw.new(ui.Layer, section.layer)
  draw.size(layer, w, box.y + ROW_H)
  local field = form.appearance(tab.saved, tab.changed)
  local row = form.columns(layer, box, section.popup, {}, {
    field("dropdown", "Buff icons", "auraBars", { choices = BUFF_ICONS }),
  }, section.view)
  return { layer = layer, show = row.show }
end

-- What src/options/tilelook reads and saves of the row chosen, whose Default reads label and shows above(field).
local function rowSource(tab, label, above)
  local saved, state = tab.saved, tab.state
  return {
    follow = { id = "default", label = label },
    get = function(field)
      return saved.auraTimers(state.row)[field]
    end,
    above = above,
    set = function(field, value, unsaved)
      if saved.setAuraTimer(state.row, field, value or "default", unsaved) then
        tab.changed()
      end
    end,
  }
end

-- The border and flash of the chosen row's icons that are missing or running out, by default the Style page's for each
-- buff kept up, as all of the Upkeep row are and some of a custom group can be. Returns their redraw.
local function alertSection(tab, x, w)
  local section = tab.scroll.section()
  local rows = tilelook.alerts(rowSource(tab, "Kept up only", function(field)
    local keeps = tab.def.custom or tab.state.row == "upkeepBuffs"
    return keeps and alerts.shared(tab.saved.appearance())[field] or alerts.OFF[field]
  end))
  local both = form.columns(section.layer, { x = x, y = 0, w = w, rowH = ROW_H }, section.popup, {
    tilelook.ALERTS,
    rows[1],
  }, { { kind = "heading", label = "" }, rows[2] }, section.view)
  section.h = both.left.h
  return both.show
end

-- A button for each of the first tab's rows, shown on that tab only, then the chosen row's Show as and bar settings
-- beside that tab's icon style. Returns its redraw, which sets the section's height.
local function displaySection(tab, x, w)
  local saved, state = tab.saved, tab.state
  local section = tab.scroll.section()
  local layer = section.layer
  heading(layer, "Display", x, 5)
  local picks = {}
  local frames = controls.optionGroup(layer)
  for i, row in ipairs(bufftabs.TABS[1].labelRows) do
    picks[i] = pickButton(tab, section, row.label, x + PICK_X + (i - 1) * (PICK_W + 6), frames, function()
      state.row = row.id
    end)
    picks[i].row = row.id
  end
  local box = { x = x, y = PICK_H + 10, w = w, rowH = ROW_H }
  local timers = timerform.create(layer, box, section.popup, {
    kind = "aura",
    get = function()
      return saved.auraTimers(state.row)
    end,
    set = function(field, value, unsaved)
      if saved.setAuraTimer(state.row, field, value, unsaved) then
        tab.changed()
      end
    end,
    width = function()
      return tab.widthOf(state.row) or saved.auraTimers(state.row).width
    end,
    look = tilelook.rows(rowSource(tab, "Default", function(field)
      return timerbars.tile(nil, field, tab.def.debuffs)
    end)),
    styleColour = {
      get = function(name)
        return saved.styleColour(name)
      end,
      set = function(name, rgb, unsaved)
        if saved.setStyleColour(name, rgb, unsaved) then
          tab.changed()
        end
      end,
    },
  }, section.view)
  -- Built last, so its list opens over the rows under it.
  local icons = iconStyle(tab, section, x + w, box)

  return function()
    section.h = box.y + timers.h()
    timers.show()
    local picking = tab.def == bufftabs.TABS[1]
    draw.set(icons.layer, "hidden", not picking or saved.auraTimers(state.row).show == "bars")
    icons.show()
    draw.set(frames.canvas, "hidden", not picking)
    for _, option in ipairs(picks) do
      draw.hideAll({ option.bg, option.label }, not picking)
      controls.showOption(option, option.row == state.row)
    end
  end
end

-- The sections, from x across w of the content of tab.scroll, tab being src/options/buffspage's tab shown. Returns
-- their redraw, for tab.state.row, or the first of the tab's rows until one is picked, and the icon chosen, its
-- src/options/bufficons tile or nil.
function buffsections.create(tab, x, w)
  local showLabels = labelsSection(tab, x, w)
  local showAlerts = alertSection(tab, x, w)
  local showDisplay = displaySection(tab, x, w)
  return function(chosen)
    if style.find(tab.def.labelRows, tab.state.row) == nil then
      tab.state.row = tab.def.labelRows[1].id
    end
    showDisplay()
    showAlerts()
    showLabels(chosen)
  end
end

return buffsections
