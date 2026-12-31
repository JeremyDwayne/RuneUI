-- The Cooldown manager page: a tab with a part for each cooldown bar, whose icons src/options/cooldownicons lists, one
-- for the ammo in use, and one for the time on the game's extra action button.
local alerts = require("src/settings/alerts")
local ammoparts = require("src/options/ammoparts")
local cooldownicons = require("src/options/cooldownicons")
local cooldownstrip = require("src/options/cooldownstrip")
local extraactionpreview = require("src/options/extraactionpreview")
local grows = require("src/lib/grows")
local rows = require("src/options/rows")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local showrules = require("src/track/showrules")
local textrows = require("src/options/textrows")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")
local timerrows = require("src/options/timerrows")

local cooldownpage = {}

local GLOBAL = rows.INHERIT_GLOBAL
-- When the setting for abilities on no action bar counts.
local OFF_BAR = "Only in Auto Revolution, which fills your main bar itself."

-- The rows of the bar called name, by section.
local function sections(ctx, name)
  local saved = ctx.saved
  local record = saved.cooldownBar(name)
  local set, setTimer = ctx.saves("setCooldownBar", name), ctx.saves("setCooldownBarTimer", name)
  local own = rows.over(function(field)
    return saved.cooldownBar(name)[field]
  end, set)
  local timer = {
    kind = "cooldown",
    get = function(field)
      return saved.cooldownBar(name).timers[field]
    end,
    set = setTimer,
  }
  local asIcons = record.timers.show ~= "bars"
  local text = textrows.over(cooldownicons.texts(ctx, name))
  local textOptions, stacksOptions, nameOptions = timerrows.textOptions(record.timers)
  local background, border = table.unpack(tilelook.rows({
    hud = saved.appearance().hudBorder,
    follow = { background = { id = "default", label = "Default" }, border = GLOBAL },
    onBar = not asIcons,
    get = function(field)
      return saved.cooldownBar(name)[field]
    end,
    above = function(field)
      return tileicon.default(field, saved.appearance().hudBorder)
    end,
    set = set,
    unset = "default",
  }))
  local expiring = tilelook.alerts({
    follow = { alertBorder = GLOBAL, alertFlash = GLOBAL },
    get = timer.get,
    above = function(field)
      return alerts.shared(saved.appearance())[field]
    end,
    set = setTimer,
    unset = "default",
  })
  -- Timer bars have a setting of their own for whether names show, and draw them in the same text.
  local nameText = text.tick("Ability name", "name", nameOptions)
  local barName = rows.over(timer.get, setTimer).tick("Ability name", "name", { id = "bar name", gear = nameText.gear })
  return {
    layout = {
      timerrows.mode(timer),
      rows.match(ctx, name),
      rows.when("Display mode", not asIcons, timerrows.layout(ctx, name, timer)),
      rows.when("Display mode", asIcons, {
        rows.fitted(ctx, name, own.number("Icon size", "size", savedcooldownbars.SIZE)),
        own.number("Icon spacing", "gap", timerbars.GAP),
        rows.grow({
          noun = "Icons",
          lines = grows.ALL_LINES,
          get = function()
            return saved.cooldownBar(name).grow
          end,
          set = function(way)
            set("grow", way)
          end,
          per = function()
            return own.number(nil, "perRow", savedcooldownbars.PER_ROW)
          end,
        }),
      }),
    },
    style = {
      rows.when("Display mode", not asIcons, timerrows.style(ctx, timer)),
      rows.when("Show icon", asIcons or record.timers.icon, { background }),
      border,
      rows.when("Display mode", asIcons, {
        own.number("Opacity on cooldown", "cooling", savedcooldownbars.COOLING),
        own.pick("Charge bars", "indicators", savedcooldownbars.INDICATORS),
        own.tick("Global cooldown swipe", "swipe", {
          gear = function()
            return { own.number("Swipe opacity", "swipeOpacity", savedcooldownbars.SWIPE_OPACITY) }
          end,
        }),
      }),
    },
    text = {
      rows.when("Display mode", asIcons, { text.tick("Duration text", "buff") }),
      text.tick("Cooldown text", "seconds", textOptions),
      rows.when("Display mode", asIcons, { text.tick("Keybind text", "keybind") }),
      text.tick("Stacks text", "count", stacksOptions),
      rows.when("Display mode", asIcons, {
        nameText,
        text.tick("Item name", "itemName", nameOptions),
        own.tick("Target debuff duration", "targetTime"),
      }),
      rows.when("Display mode", not asIcons, { barName }),
    },
    glows = rows.when("Display mode", asIcons, {
      own.pick("Active buff", "buffStyle", savedcooldownbars.BUFF_STYLES, {
        gear = function()
          return { own.tick("Also show on buff bar", "buffRow") }
        end,
      }),
      own.tick("Ready border", "readyBorder"),
      own.tick("Ready flash", "readyFlash"),
      own.tick("Revolution mark", "revolution"),
      expiring,
    }),
    visibility = {
      rows.rule(function()
        return saved.cooldownBar(name).rule
      end, function(rule)
        set("rule", rule)
      end),
      rows.when("Display mode", asIcons, {
        own.pick("Abilities", "abilities", savedcooldownbars.ABILITIES, {
          gear = function()
            return {
              own.pick("Not on an action bar", "offBar", savedcooldownbars.OFF_BAR),
              { kind = "help", label = OFF_BAR },
            }
          end,
        }),
      }),
    },
  }
end

-- The part for the bar called name. listShown is as src/options/cooldownicons takes it.
local function bar(ctx, name, listShown)
  local saved = ctx.saved
  local icons = cooldownicons.create(ctx, name, listShown)
  local own = rows.over(function(field)
    return saved.cooldownBar(name)[field]
  end, ctx.saves("setCooldownBar", name))
  return {
    id = name,
    label = saved.cooldownBar(name).title,
    group = "cooldown bars",
    element = name,
    enable = own.tick("Enable bar", "on"),
    fades = true,
    waits = function(state)
      return showrules.reason(saved.cooldownBar(name).rule, state)
    end,
    preview = cooldownstrip.create,
    icons = icons,
    sections = function(icon)
      return icon and icons.sections(icon) or sections(ctx, name)
    end,
    rename = {
      max = savedcooldownbars.TITLE_MAX,
      save = function(title)
        ctx.saves("setCooldownBar", name)("title", title)
      end,
    },
    duplicate = function()
      local why = ctx.noRoom(#icons.list())
      if why ~= nil then
        return nil, why
      end
      local copy = saved.duplicateCooldownBar(name)
      ctx.changed()
      return copy
    end,
    remove = savedcooldownbars.customNumber(name) and {
      body = "This bar, its abilities and its settings are deleted.",
      run = function()
        saved.deleteCooldownBar(name)
        ctx.changed()
      end,
    },
  }
end

-- The part for the time on the game's extra action button.
local function extraAction(ctx)
  return {
    id = "extraAction",
    label = "Extra action button",
    enable = ctx.switch("Enable timer", "extraAction"),
    preview = extraactionpreview.create,
    sections = function()
      local text = textrows.element(ctx, { extraAction = "seconds" }, nil, { onIcon = true, anySize = true })
      return { text = { text.alwaysShown("Cooldown text", "extraAction") } }
    end,
  }
end

function cooldownpage.create(ctx)
  local saved = ctx.saved
  local listShown = { style = ctx.state().style or "magic", hands = "any", variantHands = "two" }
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
          for i, name in ipairs(saved.cooldownBarNames()) do
            parts[i] = bar(ctx, name, listShown)
          end
          return parts
        end,
        move = function(name, to)
          saved.moveCooldownBar(name, to)
          ctx.changed()
        end,
        add = {
          label = "New bar",
          run = function()
            local name = saved.addCooldownBar()
            ctx.changed()
            return name
          end,
        },
      },
      { id = "ammo", label = "Ammo", parts = ammoparts.create(ctx) },
      { id = "extraAction", label = "Extra action button", parts = { extraAction(ctx) } },
    },
  }
end

return cooldownpage
