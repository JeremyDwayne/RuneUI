-- Display and Labels, under the Buffs page's icons. Display sets whether the tab's chosen HUD aura row shows as icons
-- or src/settings/timerbars bars, and on the first tab whether icons have a bar under them. Labels sets the row's
-- labels.
local bufftabs = require("src/options/bufftabs")
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local labels = require("src/settings/labels")
local labeltable = require("src/options/labeltable")
local savedappearance = require("src/settings/savedappearance")
local style = require("src/settings/style")
local timerbars = require("src/settings/timerbars")
local tilelook = require("src/options/tilelook")
local timerform = require("src/options/timerform")

local buffsections = {}

-- The buttons that pick an aura row: where they start right of Display's heading, and each one's size.
local PICK_X = 90
local PICK_W = 140
local PICK_H = 28
local ROW_H = 38
-- What the appearance's auraBars picks from.
local BUFF_ICONS = { { id = false, label = "Plain" }, { id = true, label = "With bars" } }
-- Every row has a Time and a Stacks label, so one table serves them all.
local LABELS = { { id = "Time", label = "Time left" }, { id = "Stacks", label = "Stacks" } }

local function named(parent, label, x, y, w)
  local t = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x, y, w, 22)
  draw.set(t, "content", label)
  return t
end

local function heading(parent, label, x, y)
  draw.set(named(parent, label, x, y, PICK_X), "rgb", draw.WINDOW.accent)
end

-- The label table of the row chosen, whose labels a custom group keeps itself. Returns its redraw.
local function labelsSection(tab, x, w)
  local saved, state = tab.saved, tab.state
  local section = tab.scroll.section()
  heading(section.layer, "Labels", x, 0)
  local function group()
    return saved.buffGroup(state.row)
  end
  local rows = labeltable.create(section.layer, x, 26, w, LABELS, {
    icon = true,
    popup = section.popup,
    saved = saved,
    changed = tab.changed,
    get = function(id)
      return group() and group().labels[id] or saved.appearance().labels[state.row .. id]
    end,
    set = function(id, ...)
      return group() and saved.setBuffGroupLabel(state.row, id, ...) or saved.setElementLabel(state.row .. id, ...)
    end,
    points = function(id, step)
      if id == "Time" then
        return labels.timePoints({ size = "hud" }, { step = step }, tab.iconSize(state.row))
      end
      return style.ROLES.small + step
    end,
    reset = function()
      if group() then
        saved.resetBuffGroupLabels(state.row)
      else
        saved.resetElementLabels(savedappearance.LABEL_GROUPS[state.row])
      end
    end,
  }, section.view)
  section.h = 26 + rows.h
  return rows.show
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

-- A button for each of the first tab's rows, shown on that tab only, then the chosen row's Show as and bar settings
-- beside that tab's icon style. Returns its redraw, which sets the section's height.
local function displaySection(tab, x, w)
  local saved, state, scroll = tab.saved, tab.state, tab.scroll
  local section = scroll.section()
  local layer = section.layer
  heading(layer, "Display", x, 5)
  local picks = {}
  local frames = controls.optionGroup(layer)
  for i, row in ipairs(bufftabs.TABS[1].labelRows) do
    local pickX = x + PICK_X + (i - 1) * (PICK_W + 6)
    picks[i] = controls.option(layer, row.label, pickX, 0, PICK_W, PICK_H, function(_, cy)
      if scroll.inView(section.y + cy) then
        tab.popup.close()
        state.row = row.id
        tab.redraw()
      end
    end, frames)
    picks[i].row = row.id
    scroll.wheel(picks[i].bg)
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
    look = tilelook.rows({
      follow = { id = "default", label = "Default" },
      get = function(field)
        return saved.auraTimers(state.row)[field]
      end,
      above = function(field)
        return timerbars.tile(nil, field, tab.def.debuffs)
      end,
      set = function(field, value, unsaved)
        if saved.setAuraTimer(state.row, field, value or "default", unsaved) then
          tab.changed()
        end
      end,
    }),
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

-- Both sections, from x across w of the content of tab.scroll, tab being src/options/buffspage's tab shown. Returns
-- their redraw, for tab.state.row, or the first of the tab's rows until one is picked.
function buffsections.create(tab, x, w)
  local showLabels = labelsSection(tab, x, w)
  local showDisplay = displaySection(tab, x, w)
  return function()
    if style.find(tab.def.labelRows, tab.state.row) == nil then
      tab.state.row = tab.def.labelRows[1].id
    end
    showDisplay()
    showLabels()
  end
end

return buffsections
