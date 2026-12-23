-- The Cooldown manager's Look, Labels and When to show tabs. Each fills its tab's layer in box, { x, y, w, rowH },
-- for bar, src/options/cooldownpage's chosen bar, and returns its redraw.
local alerts = require("src/settings/alerts")
local controls = require("src/ui/controls")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local grows = require("src/lib/grows")
local growrows = require("src/options/growrows")
local labeltable = require("src/options/labeltable")
local ruleform = require("src/options/ruleform")
local savedappearance = require("src/settings/savedappearance")
local savedgroups = require("src/settings/savedgroups")
local showrules = require("src/track/showrules")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerform = require("src/options/timerform")

local cooldowntabs = {}

local BUTTON_H = 28

-- Makes form rows for the bar's settings.
local function barFields(bar)
  return form.fields(function(name)
    return bar.group()[name]
  end, function(name, value, unsaved)
    if bar.saved.setGroup(bar.state.bar, name, value, unsaved) then
      bar.changed()
    end
  end)
end

function cooldowntabs.look(layer, box, bar)
  local saved = bar.saved
  local field = barFields(bar)
  -- The background and border of the bar's icons, which follow every bar's until set, and every bar's.
  local ownLook = tilelook.barRows(saved, function(name)
    return bar.group()[name]
  end, function(name, value, unsaved)
    if saved.setGroup(bar.state.bar, name, value, unsaved) then
      bar.changed()
    end
  end)
  local sharedLook = tilelook.rows({
    follow = { id = "default", label = "Default" },
    get = function(name)
      return saved.tileColours()[name]
    end,
    above = function(name)
      return tileicon.default(name, saved.appearance().hudBorder)
    end,
    set = function(name, value, unsaved)
      if saved.setTileColour(name, value or "default", unsaved) then
        bar.changed()
      end
    end,
  })

  -- The heading of the column at x, over its rows.
  local columnW = form.columnW(box.w)
  local function heading(parent, x, label)
    form.create(parent, { x = x, y = box.y, w = columnW, rowH = box.rowH }, bar.popup, {
      { kind = "heading", label = label },
    })
  end
  heading(layer, box.x, "This bar")
  local under = { x = box.x, y = box.y + form.HEAD_H, w = box.w, rowH = box.rowH }

  -- The icons' settings, shown while the bar shows as icons, with the left column under Show as.
  local icons = draw.new(ui.Layer, layer)
  -- Tall enough for a dropdown's list to open below the last row.
  draw.size(icons, under.x + under.w, under.y + 11 * under.rowH)
  heading(icons, box.x + box.w - columnW, "Every bar")
  local appearance = form.appearance(saved, bar.changed)
  local iconRows = form.columns(icons, under, bar.popup, {
    { kind = "skip", count = 1 },
    field("stepper", "Icon size", "size", { limits = { min = savedgroups.SIZE_MIN, max = savedgroups.SIZE_MAX } }),
    field("stepper", "Spacing", "gap", { limits = { min = 0, max = savedgroups.GAP_MAX } }),
    growrows.create(field, "Icons", { name = "grow", row = { choices = grows.ALL } }, {
      name = "perRow",
      row = { limits = { min = 1, max = savedgroups.PER_ROW_MAX } },
    }),
    ownLook,
    field("stepper", "Cooling opacity %", "cooling", { limits = { min = 0, max = 100 }, step = 2 }),
    field("check", "Border when ready", "readyBorder"),
    field("check", "Flash when ready", "readyFlash"),
  }, {
    sharedLook,
    appearance("check", "Global cooldown swipe", "globalSwipe"),
    appearance("stepper", "Swipe opacity %", "swipeOpacity", {
      limits = savedappearance.SWIPE_OPACITY,
      step = savedappearance.OPACITY_STEP,
      faded = function()
        return not saved.appearance().globalSwipe
      end,
    }),
  })
  -- Show as, and the bars' settings while the bar shows as bars.
  local timers = timerform.create(layer, under, bar.popup, {
    kind = "cooldown",
    look = ownLook,
    get = function()
      return bar.group().timers
    end,
    set = function(name, value, unsaved)
      if saved.setGroupTimer(bar.state.bar, name, value, unsaved) then
        bar.changed()
      end
    end,
  })

  return function()
    draw.set(icons, "hidden", bar.group().timers.show == "bars")
    iconRows.show()
    timers.show()
  end
end

function cooldowntabs.rules(layer, box, bar)
  local saved, field = bar.saved, barFields(bar)
  local rule = field(nil, nil, "rule")
  return form.columns(layer, box, bar.popup, ruleform.rows("Show bar", showrules.SHOWS, rule.get, rule.set), {
    field("dropdown", "Show abilities", "abilities", { choices = savedgroups.ABILITIES }),
    field("check", "Also show the buff in its buff row", "buffRow"),
    field("check", "Show debuff time on your target", "targetTime"),
    tilelook.ALERTS,
    tilelook.alerts({
      follow = { id = "default", label = "Style page" },
      get = function(name)
        return bar.group().timers[name]
      end,
      above = function(name)
        return alerts.shared(saved.appearance())[name]
      end,
      set = function(name, value, unsaved)
        if saved.setGroupTimer(bar.state.bar, name, value or "default", unsaved) then
          bar.changed()
        end
      end,
    }),
  }).show
end

-- The table of the bar's labels, how its icons show a running buff, the edge their bars are on, and a button that
-- copies all of it to every bar beside the table's Reset labels.
function cooldowntabs.labels(layer, box, bar)
  local saved, popup = bar.saved, bar.popup
  local tableH = labeltable.height(#tileicon.LABELS)
  local buffY = box.y + tableH + 8
  local buttonsY = buffY + box.rowH + 12
  local labels = labeltable.create(layer, box.x, box.y, box.w, tileicon.LABELS, {
    icon = true,
    popup = popup,
    saved = saved,
    changed = bar.changed,
    get = function(id)
      return bar.group().labels[id]
    end,
    set = function(...)
      return saved.setLabel(bar.state.bar, ...)
    end,
    points = function(id, step)
      return cooldowntile.points(id, bar.group().size, { step = step })
    end,
    reset = function()
      saved.resetLabels(bar.state.bar)
    end,
    resetAt = { x = 180, y = buttonsY - box.y - tableH, w = 130 },
  })
  controls.askButton(layer, "Copy to every bar", "Click to copy", box.x, buttonsY, 170, BUTTON_H, function()
    popup.close()
    saved.copyLabels(bar.state.bar)
    bar.changed()
  end)
  local field = barFields(bar)
  local rows = form.columns(layer, { x = box.x, y = buffY, w = box.w, rowH = box.rowH }, popup, {
    field("dropdown", "While a buff runs", "buffStyle", { choices = savedgroups.BUFF_STYLES }),
  }, {
    field("dropdown", "Charge and stack bars", "indicators", { choices = savedgroups.INDICATORS }),
  })

  return function()
    labels.show()
    rows.show()
  end
end

return cooldowntabs
