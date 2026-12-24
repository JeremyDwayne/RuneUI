-- The Buffs and debuffs page: a tab for the bars of buffs and one for those of debuffs, whose icons
-- src/options/bufficons lists, and one for what is hidden.
local alerts = require("src/settings/alerts")
local aurarows = require("src/data/aurarows")
local bufficons = require("src/options/bufficons")
local buffstrip = require("src/options/buffstrip")
local grows = require("src/lib/grows")
local hiddenlists = require("src/options/hiddenlists")
local rows = require("src/options/rows")
local savedappearance = require("src/settings/savedappearance")
local savedbuffgroups = require("src/settings/savedbuffgroups")
local textrows = require("src/options/textrows")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")
local timerrows = require("src/options/timerrows")

local buffspage = {}

local GLOBAL = { id = "default", label = "Inherit (Global)" }
local DEFAULT = { id = "default", label = "Default" }
local ICON_LINES = { DEFAULT, table.unpack(grows.ALL_LINES) }
-- The bars that are built in, by name, and those of them that hold buffs, in the order the page lists them.
local BUILT_IN = {}
for _, def in ipairs(aurarows) do
  BUILT_IN[def.name] = def
end
local BUFFS = { "combatBuffs", "upkeepBuffs" }

-- Makers of rows for the src/settings/savedbuffgroups record of an added bar.
local function addedRows(ctx, name)
  return rows.over(function(field)
    return ctx.saved.buffGroup(name)[field]
  end, ctx.saves("setBuffGroup", name))
end

-- The rows of the bar called name, by section. def is its src/data/aurarows entry, or nil for an added one.
local function sections(ctx, name, def)
  local saved, hudRows = ctx.saved, ctx.hudRows
  local function get(field)
    return saved.auraTimers(name)[field]
  end
  local set = ctx.saves("setAuraTimer", name)
  local timer = {
    kind = "aura",
    get = get,
    set = set,
    width = function()
      return ctx.widthOf(name) or get("width")
    end,
  }
  local own = rows.over(get, set)
  local asIcons, debuffs = get("show") ~= "bars", def ~= nil and def.debuff
  -- The buffs to keep up can show while missing, and take the marks Global settings gives those.
  local keeps = def == nil or def.kept
  local background, border = table.unpack(tilelook.rows({
    follow = { background = DEFAULT, border = debuffs and DEFAULT or GLOBAL },
    get = get,
    above = function(field)
      return timerbars.tile(nil, field, debuffs)
    end,
    set = set,
    unset = "default",
  }))
  local expiring, flash = table.unpack(tilelook.alerts({
    follow = keeps and { alertBorder = GLOBAL, alertFlash = GLOBAL } or {},
    get = get,
    above = function(field)
      return keeps and alerts.shared(saved.appearance())[field] or alerts.OFF[field]
    end,
    set = set,
    unset = "default",
  }))
  local text = textrows.over(bufficons.texts(ctx, name))
  local textOptions, stacksOptions = timerrows.textOptions(saved.auraTimers(name))
  return {
    layout = {
      timerrows.mode(timer),
      rows.when(not asIcons, timerrows.layout(timer)),
      rows.when(asIcons, {
        def and hudRows.number("Icon size", name .. "Icon", savedappearance.AURA_ICON)
          or addedRows(ctx, name).number("Icon size", "size", savedappearance.AURA_ICON),
        rows.grow({
          noun = "Icons",
          lines = ICON_LINES,
          get = function()
            return get("iconGrow")
          end,
          set = function(way)
            set("iconGrow", way)
          end,
          per = function()
            return own.number(nil, "iconsPer", timerbars.PER)
          end,
        }),
      }),
    },
    style = {
      rows.when(not asIcons, timerrows.style(ctx, timer)),
      rows.when(asIcons or get("icon"), { background }),
      border,
      rows.when(asIcons, { own.tick("Duration bar", "iconBar") }),
    },
    text = {
      text.tick("Duration text", "Time", textOptions),
      text.tick("Stacks text", "Stacks", stacksOptions),
      asIcons and text.tick("Name text", "Name") or own.tick("Name text", "name"),
    },
    glows = { expiring, rows.when(asIcons or get("icon"), { flash }) },
    visibility = {
      keeps and own.pick("Buffs", "shown", timerbars.SHOWN),
      not debuffs and hudRows.tick("Hide game buff bars", "hideBuffBars"),
      name == "playerDebuffs" and hudRows.tick("Hide game debuff bars", "hideDebuffBars"),
      rows.onGlobal(ctx, "Out of combat"),
    },
  }
end

-- The part for the bar called name, a built-in or an added one.
local function bar(ctx, name)
  local saved, def = ctx.saved, BUILT_IN[name]
  local icons = bufficons.create(ctx, name, def)
  local part = {
    id = name,
    group = "buff and debuff bars",
    element = name,
    fades = true,
    waits = function(state)
      if def ~= nil and def.tracks == "target" and not state.hasTarget then
        return "no target"
      end
      return #icons.list() == 0 and "nothing on it yet" or nil
    end,
    preview = buffstrip.create,
    icons = icons,
    sections = function(icon)
      return icon and icons.sections(icon) or sections(ctx, name, def)
    end,
  }
  if def ~= nil then
    part.label, part.enable = def.label, ctx.switch("Enable bar", name)
    return part
  end
  part.label, part.enable = saved.buffGroup(name).title, addedRows(ctx, name).tick("Enable bar", "on")
  part.rename = {
    max = savedbuffgroups.TITLE_MAX,
    save = function(title)
      ctx.saves("setBuffGroup", name)("title", title)
    end,
  }
  function part.duplicate()
    local why = ctx.noRoom(#icons.list())
    if why ~= nil then
      return nil, why
    end
    local copy = saved.duplicateBuffGroup(name)
    ctx.changed()
    return copy
  end
  part.remove = {
    body = "This bar and its settings are deleted. Its buffs stay on their own bars.",
    run = function()
      saved.deleteBuffGroup(name)
      ctx.changed()
    end,
  }
  return part
end

function buffspage.create(ctx)
  local saved = ctx.saved
  local function buffs()
    local parts = {}
    for _, names in ipairs({ BUFFS, saved.buffGroupNames() }) do
      for _, name in ipairs(names) do
        parts[#parts + 1] = bar(ctx, name)
      end
    end
    return parts
  end
  return {
    id = "buffs",
    label = "Buffs and debuffs",
    switch = ctx.switch("Buffs and debuffs", "buffRows"),
    tabs = {
      {
        id = "buffs",
        label = "Buffs",
        parts = buffs,
        fixed = #BUFFS,
        move = function(name, to)
          saved.moveBuffGroup(name, to - #BUFFS)
          ctx.changed()
        end,
        add = {
          label = "New bar",
          run = function()
            local name = saved.addBuffGroup()
            ctx.changed()
            return name
          end,
        },
      },
      { id = "debuffs", label = "Debuffs", parts = { bar(ctx, "playerDebuffs"), bar(ctx, "targetDebuffs") } },
      { id = "hidden", label = "Hidden", parts = { { id = "hidden", label = "Hidden", body = hiddenlists.create } } },
    },
  }
end

return buffspage
