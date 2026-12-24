-- The Cooldown manager page: a tab with a part for each cooldown bar, whose icons src/options/cooldownicons lists, and
-- a tab for the ammo in use.
local alerts = require("src/settings/alerts")
local ammoparts = require("src/options/ammoparts")
local cooldownicons = require("src/options/cooldownicons")
local cooldownstrip = require("src/options/cooldownstrip")
local grows = require("src/lib/grows")
local rows = require("src/options/rows")
local savedgroups = require("src/settings/savedgroups")
local showrules = require("src/track/showrules")
local textrows = require("src/options/textrows")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerrows = require("src/options/timerrows")

local cooldownpage = {}

local GLOBAL = { id = "default", label = "Inherit (Global)" }

-- The rows of the bar called name, over its settings, own, and those of its timer bars, timer.
local function sections(ctx, name)
  local saved = ctx.saved
  local group = saved.group(name)
  local set, setTimer = ctx.saves("setGroup", name), ctx.saves("setGroupTimer", name)
  local own = rows.over(function(field)
    return saved.group(name)[field]
  end, set)
  local timer = {
    kind = "cooldown",
    get = function(field)
      return saved.group(name).timers[field]
    end,
    set = setTimer,
  }
  local bars = group.timers.show == "bars"
  -- A list of timer bars has only the bars that are cooling, and a place for each of their texts. A bar with no icon
  -- writes its stacks after its name, as that draws.
  local text, placed = textrows.over(cooldownicons.texts(ctx, name)), { placed = not bars }
  local stacks = { placed = not bars, styled = not bars or group.timers.icon }
  local background, border = table.unpack(tilelook.rows({
    follow = { background = { id = "default", label = "Default" }, border = GLOBAL },
    get = function(field)
      return saved.group(name)[field]
    end,
    above = function(field)
      return tileicon.default(field, saved.appearance().hudBorder)
    end,
    set = function(field, value, unsaved)
      set(field, value or "default", unsaved)
    end,
  }))
  local expiring = tilelook.alerts({
    follow = { alertBorder = GLOBAL, alertFlash = GLOBAL },
    get = timer.get,
    above = function(field)
      return alerts.shared(saved.appearance())[field]
    end,
    set = function(field, value, unsaved)
      setTimer(field, value or "default", unsaved)
    end,
  })
  local nameText = text.tick("Ability name", "name", placed)
  if bars then
    -- Whether the bars show names is a setting of theirs.
    local shown = rows.over(timer.get, setTimer).tick("Ability name", "name")
    nameText.get, nameText.set = shown.get, shown.set
  end
  return {
    layout = {
      timerrows.mode(timer),
      rows.when(bars, timerrows.layout(timer)),
      rows.when(not bars, {
        own.number("Icon size", "size", savedgroups.SIZE),
        own.number("Icon spacing", "gap", savedgroups.GAP),
        rows.grow({
          noun = "Icons",
          lines = grows.ALL_LINES,
          get = function()
            return saved.group(name).grow
          end,
          set = function(way)
            set("grow", way)
          end,
          per = function()
            return own.number(nil, "perRow", savedgroups.PER_ROW)
          end,
        }),
      }),
    },
    style = {
      rows.when(bars, timerrows.style(ctx, timer)),
      rows.when(not bars or group.timers.icon, { background }),
      border,
      rows.when(not bars, {
        own.number("Opacity on cooldown", "cooling", savedgroups.COOLING),
        own.pick("Charge bars", "indicators", savedgroups.INDICATORS),
        own.tick("Global cooldown swipe", "swipe", {
          gear = function()
            return { own.number("Swipe opacity", "swipeOpacity", savedgroups.SWIPE_OPACITY) }
          end,
        }),
      }),
    },
    text = {
      rows.when(not bars, { text.tick("Duration text", "buff") }),
      text.tick("Cooldown text", "seconds", placed),
      rows.when(not bars, { text.tick("Keybind text", "keybind") }),
      text.tick("Stacks text", "count", stacks),
      nameText,
      rows.when(not bars, {
        text.tick("Item name", "itemName"),
        own.tick("Target debuff duration", "targetTime"),
      }),
    },
    glows = rows.when(not bars, {
      own.pick("Active buff", "buffStyle", savedgroups.BUFF_STYLES),
      own.tick("Ready border", "readyBorder"),
      own.tick("Ready flash", "readyFlash"),
      expiring,
    }),
    visibility = {
      rows.rule(function()
        return saved.group(name).rule
      end, function(rule)
        set("rule", rule)
      end),
      rows.when(not bars, {
        own.pick("Abilities", "abilities", savedgroups.ABILITIES),
        own.tick("Also show on buff bar", "buffRow"),
      }),
    },
  }
end

-- The part for the bar called name. editing is as src/options/cooldownicons takes it.
local function bar(ctx, name, editing)
  local saved = ctx.saved
  local icons = cooldownicons.create(ctx, name, editing)
  local own = rows.over(function(field)
    return saved.group(name)[field]
  end, ctx.saves("setGroup", name))
  return {
    id = name,
    label = saved.group(name).title,
    group = "cooldown bars",
    element = name,
    enable = own.tick("Enable bar", "on"),
    fades = true,
    waits = function(state)
      return showrules.reason(saved.group(name).rule, state)
    end,
    preview = cooldownstrip.create,
    icons = icons,
    sections = function(icon)
      return icon and icons.sections(icon) or sections(ctx, name)
    end,
    rename = {
      max = savedgroups.TITLE_MAX,
      save = function(title)
        ctx.saves("setGroup", name)("title", title)
      end,
    },
    duplicate = function()
      local why = ctx.noRoom(#icons.list())
      if why ~= nil then
        return nil, why
      end
      local copy = saved.duplicateGroup(name)
      ctx.changed()
      return copy
    end,
    remove = savedgroups.customNumber(name) and {
      body = "The bar goes, with its abilities and its settings.",
      run = function()
        saved.deleteGroup(name)
        ctx.changed()
      end,
    },
  }
end

function cooldownpage.create(ctx)
  local saved = ctx.saved
  local editing = { style = ctx.state().style or "magic", hands = "any", wield = "two" }
  return {
    id = "cooldowns",
    label = "Cooldown manager",
    switch = ctx.switch("Cooldown manager", "cooldownBars"),
    tabs = {
      {
        id = "bars",
        label = "Cooldown bars",
        parts = function()
          local parts = {}
          for i, name in ipairs(saved.groupNames()) do
            parts[i] = bar(ctx, name, editing)
          end
          return parts
        end,
        move = function(name, to)
          saved.moveGroup(name, to)
          ctx.changed()
        end,
        add = {
          label = "New bar",
          run = function()
            local name = saved.addGroup()
            ctx.changed()
            return name
          end,
        },
      },
      { id = "ammo", label = "Ammo", parts = ammoparts.create(ctx) },
    },
  }
end

return cooldownpage
