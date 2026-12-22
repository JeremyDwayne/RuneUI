-- The Cooldown manager's Look, Labels and When to show tabs. Each fills its tab's layer in box, { x, y, w, rowH },
-- for bar, src/options/cooldownpage's chosen bar, and returns its redraw.
local controls = require("src/ui/controls")
local cooldowntile = require("src/elements/cooldowntile")
local draw = require("src/ui/draw")
local form = require("src/ui/form")
local labeltable = require("src/options/labeltable")
local ruleform = require("src/options/ruleform")
local savedappearance = require("src/settings/savedappearance")
local savedgroups = require("src/settings/savedgroups")
local showrules = require("src/track/showrules")
local tileicon = require("src/settings/tileicon")
local timerform = require("src/options/timerform")

local cooldowntabs = {}

local BUTTON_H = 28
local GROWS = {
  { id = "up", label = "Up" },
  { id = "down", label = "Down" },
  { id = "left", label = "Left" },
  { id = "right", label = "Right" },
}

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
  -- Makes rows for the tile colours every bar shares.
  local shared = form.fields(function(name)
    return saved.tileColours()[name]
  end, function(name, value, unsaved)
    if saved.setTileColour(name, value, unsaved) then
      bar.changed()
    end
  end)
  -- The rows for a tile colour, "background" or "border": the bar's, which follows every bar's on All bars, and every
  -- bar's, Default until set.
  local function ownColour(label, name)
    return field("colour", label, name, {
      choices = { { id = "all", label = "All bars" } },
      rgbOf = function(colour)
        return savedgroups.tileRgb({ [name] = colour }, saved.tileColours(), name)
      end,
    })
  end
  local function sharedColour(label, name)
    return shared("colour", label, name, {
      choices = { { id = "default", label = "Default" } },
      rgbOf = function(colour)
        return savedgroups.tileRgb({}, { [name] = colour }, name)
      end,
    })
  end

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
    field("stepper", function()
      local grow = bar.group().grow
      return (grow == "left" or grow == "right") and "Icons per column" or "Icons per row"
    end, "perRow", { limits = { min = 1, max = savedgroups.PER_ROW_MAX } }),
    field("stepper", "Spacing", "gap", { limits = { min = 0, max = savedgroups.GAP_MAX } }),
    field("dropdown", "Grow", "grow", { choices = GROWS }),
    ownColour("Background", "background"),
    ownColour("Border", "border"),
    field("stepper", "Cooling opacity %", "cooling", { limits = { min = 0, max = 100 }, step = 2 }),
    field("check", "Border when ready", "readyBorder"),
    field("check", "Flash when ready", "readyFlash"),
  }, {
    sharedColour("Background", "background"),
    sharedColour("Border", "border"),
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
  local field = barFields(bar)
  local rule = field(nil, nil, "rule")
  return form.columns(layer, box, bar.popup, ruleform.rows("Show bar", showrules.SHOWS, rule.get, rule.set), {
    field("dropdown", "Show abilities", "abilities", { choices = savedgroups.ABILITIES }),
    field("check", "Also show the buff in its buff row", "buffRow"),
    field("check", "Show debuff time on your target", "targetTime"),
    field("check", "Warn when missing or running out", "warn"),
  }).show
end

-- The table of the bar's labels, how its icons show a running buff, and a button that copies the labels to every bar
-- beside the table's Reset labels.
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
  local buffRow = form.create(layer, { x = box.x, y = buffY, w = form.columnW(box.w), rowH = box.rowH }, popup, {
    barFields(bar)("dropdown", "While a buff runs", "buffStyle", { choices = savedgroups.BUFF_STYLES }),
  })

  return function()
    labels.show()
    buffRow.show()
  end
end

return cooldowntabs
