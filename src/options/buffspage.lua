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
-- The src/data/aurarows bars by name, and the buff bars that are built in, in the order the page lists them.
local ROWS = {}
for _, row in ipairs(aurarows) do
  ROWS[row.name] = row
end
local BUFFS = { "combatBuffs", "upkeepBuffs" }

-- The rows of the bar called name, row being its src/data/aurarows entry or nil for an added one.
local function sections(ctx, name, row)
  local saved, look = ctx.saved, ctx.look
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
  local bars, debuffs = get("show") == "bars", row ~= nil and row.debuff
  -- The buffs to keep up can show while missing, and take the marks Global settings gives those.
  local keeps = row == nil or row.kept
  local function save(field, value, unsaved)
    set(field, value or "default", unsaved)
  end
  local background, border = table.unpack(tilelook.rows({
    follow = { background = DEFAULT, border = debuffs and DEFAULT or GLOBAL },
    get = get,
    above = function(field)
      return timerbars.tile(nil, field, debuffs)
    end,
    set = save,
  }))
  local expiring, flash = table.unpack(tilelook.alerts({
    follow = keeps and { alertBorder = GLOBAL, alertFlash = GLOBAL } or {},
    get = get,
    above = function(field)
      return keeps and alerts.shared(saved.appearance())[field] or alerts.OFF[field]
    end,
    set = save,
  }))
  -- A timer bar has a place for each of its texts, its name draws as its time does, and with no icon its stacks do.
  local text, placed = textrows.over(bufficons.texts(ctx, name)), { placed = not bars }
  return {
    layout = {
      timerrows.mode(timer),
      rows.when(bars, timerrows.layout(timer)),
      rows.when(not bars, {
        row and look.number("Icon size", name .. "Icon", savedappearance.AURA_ICON) or {
          kind = "number",
          label = "Icon size",
          limits = savedappearance.AURA_ICON,
          get = function()
            return saved.buffGroup(name).size
          end,
          set = function(size)
            ctx.saves("setBuffGroup", name)("size", size)
          end,
        },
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
      rows.when(bars, timerrows.style(ctx, timer)),
      rows.when(not bars or get("icon"), { background }),
      border,
      rows.when(not bars, { own.tick("Duration bar", "iconBar") }),
    },
    text = {
      text.tick("Duration text", "Time", placed),
      text.tick("Stacks text", "Stacks", { placed = not bars, styled = not bars or get("icon") }),
      bars and own.tick("Name text", "name") or text.tick("Name text", "Name"),
    },
    glows = { expiring, rows.when(not bars or get("icon"), { flash }) },
    visibility = {
      keeps and own.pick("Buffs", "shown", timerbars.SHOWN),
      not debuffs and look.tick("Hide game buff bars", "hideBuffBars"),
      name == "playerDebuffs" and look.tick("Hide game debuff bars", "hideDebuffBars"),
      rows.onGlobal(ctx, "Out of combat"),
    },
  }
end

-- The part for the bar called name, a src/data/aurarows or an added one.
local function bar(ctx, name)
  local saved, row = ctx.saved, ROWS[name]
  local icons = bufficons.create(ctx, name, row)
  local part = {
    id = name,
    group = "buff and debuff bars",
    element = name,
    fades = true,
    waits = function(state)
      if row ~= nil and row.tracks == "target" and not state.hasTarget then
        return "no target"
      end
      return #icons.list() == 0 and "nothing on it yet" or nil
    end,
    preview = buffstrip.create,
    icons = icons,
    sections = function(icon)
      return icon and icons.sections(icon) or sections(ctx, name, row)
    end,
  }
  if row ~= nil then
    part.label, part.enable = row.label, ctx.switch("Enable bar", name)
    return part
  end
  local set = ctx.saves("setBuffGroup", name)
  part.label = saved.buffGroup(name).title
  part.enable = rows
    .over(function(field)
      return saved.buffGroup(name)[field]
    end, set)
    .tick("Enable bar", "on")
  part.rename = {
    max = savedbuffgroups.TITLE_MAX,
    save = function(title)
      set("title", title)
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
    body = "The bar goes, with its settings. Its buffs stay on their own bars.",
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
