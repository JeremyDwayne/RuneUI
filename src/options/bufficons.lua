-- The icons of a bar of buffs or debuffs in the options window: which it holds, adding, moving and removing them, and
-- the settings a buff or debuff has of its own, which it keeps on every bar. A bar is one of src/data/aurarows, or an
-- added one, which holds buffs, debuffs and abilities, whose buffs it shows, all as src/settings/savedbuffgroups
-- entries.
local alerts = require("src/settings/alerts")
local auralists = require("src/track/auralists")
local editor = require("src/lib/editor")
local labels = require("src/settings/labels")
local presets = require("src/data/presets")
local rows = require("src/options/rows")
local savedauras = require("src/settings/savedauras")
local savedbuffgroups = require("src/settings/savedbuffgroups")
local search = require("src/options/search")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local bufficons = {}

local INHERIT = { id = "bar", label = "Inherit (Bar)" }
-- The built-in bars each kind can be on, by what src/settings/savedauras saves for it, a buff's category or whether a
-- debuff is tracked, with the bar's name.
local HOMES = {
  buffs = {
    { id = "combat", label = "Combat buffs", name = "combatBuffs" },
    { id = "upkeep", label = "Upkeep buffs", name = "upkeepBuffs" },
    { id = "hidden", label = "Hidden" },
  },
  player = { { id = true, label = "Player debuffs", name = "playerDebuffs" }, { id = false, label = "Hidden" } },
  target = { { id = true, label = "Target debuffs", name = "targetDebuffs" }, { id = false, label = "Hidden" } },
}
-- What src/data/catalog calls each kind, and what a found debuff says it is.
local CATALOG = { buffs = "buff", player = "debuff", target = "target" }
local TAGS = { player = "Debuff on you", target = "Debuff you inflict" }

-- src/track/auralists' lists of what every built-in bar holds and hides, in the order they show.
function bufficons.lists(saved)
  local tracked = { target = saved.tracked("target"), player = saved.tracked("player") }
  return auralists.groups(saved.auras(), tracked, saved.orders())
end

-- The home of the buff or debuff of kind saved under key, its icon or an ability's key, or nil before its first
-- showing.
local function homeOf(ctx, kind, key)
  local saved = ctx.saved
  for _, sprite in ipairs(type(key) == "string" and ctx.tracker.buffSprites(key) or { key }) do
    if kind ~= "buffs" then
      return auralists.tracked(kind, saved.tracked(kind), sprite)
    end
    local category = saved.auras()[tostring(sprite)]
    if category ~= nil then
      return category ~= "removed" and category or "hidden"
    end
  end
end

-- Puts a buff or debuff in home, under every icon the game can show it as.
function bufficons.setHome(ctx, kind, key, home)
  local saved = ctx.saved
  for _, sprite in ipairs(type(key) == "string" and ctx.tracker.buffSprites(key) or { key }) do
    if kind == "buffs" then
      saved.setAuraCategory(sprite, home)
    else
      saved.setTracked(kind, sprite, home)
    end
  end
  ctx.changed()
end

function bufficons.name(ctx, entry)
  local _, key = savedauras.kindOf(entry)
  return type(key) == "string" and ctx.ability(key).name or ctx.auraInfo(key).name or "Unknown effect"
end

-- The picture of entry, an ability's for one that shows its buff, or nil.
function bufficons.sprite(ctx, entry)
  local _, key = savedauras.kindOf(entry)
  return type(key) == "string" and ctx.ability(key).icon or type(key) == "number" and key or nil
end

-- The src/options/textrows source for the texts on the icons of the bar called name.
function bufficons.texts(ctx, name)
  local saved = ctx.saved
  local added = saved.buffGroup(name) ~= nil
  local put = added and ctx.saves("setBuffGroupLabel", name)
    or function(id, ...)
      ctx.saves("setElementLabel")(name .. id, ...)
    end
  return textrows.source(
    saved.appearance(),
    function(id)
      return added and saved.buffGroup(name).labels[id] or saved.appearance().labels[name .. id]
    end,
    put,
    function(id, step)
      local size = added and saved.buffGroup(name).size or saved.appearance()[name .. "Icon"]
      return id == "Time" and labels.timePoints({ size = "hud" }, { step = step }, size) or style.ROLES.small + step
    end,
    true
  )
end

-- Every effect of kind to add: those the game lists, those the player has met, and for buffs what can be worn, as a
-- pocket item shows on the buff bar as itself.
local function effects(ctx, kind)
  local saved, seen, listed = ctx.saved, {}, {}
  for key in pairs(kind == "buffs" and saved.auras() or saved.tracked(kind)) do
    seen[#seen + 1] = tonumber(key)
  end
  table.sort(seen)
  local found = search.withSeen(ctx.catalog, CATALOG[kind], seen, ctx.auraInfo)
  for _, row in ipairs(found) do
    listed[row.sprite] = true
  end
  for _, row in ipairs(kind == "buffs" and ctx.items.rows() or {}) do
    if not listed[row.sprite] then
      found[#found + 1] = row
    end
  end
  return found
end

-- What an added bar can hold: abilities by key, whose buff shows under whatever icon the game gives it, then every
-- other buff, and every debuff by its entry.
local function everyEffect(ctx, entries)
  local keys, out, byIcon = { table.unpack(presets.DAMAGE_REDUCTION) }, {}, {}
  for _, entry in ipairs(entries) do
    local _, key = savedauras.kindOf(entry)
    if type(key) == "string" and util.indexOf(keys, key) == nil then
      keys[#keys + 1] = key
    end
  end
  for _, key in ipairs(keys) do
    local found = ctx.ability(key)
    if found.icon ~= nil and found.name ~= nil then
      byIcon[found.icon] = true
      out[#out + 1] = { key = key, sprite = found.icon, name = found.name, source = "Abilities" }
    end
  end
  for _, row in ipairs(effects(ctx, "buffs")) do
    out[#out + 1] = not byIcon[row.sprite] and row or nil
  end
  for kind, tag in pairs(TAGS) do
    for _, row in ipairs(effects(ctx, kind)) do
      local copy = util.copy(row)
      copy.key, copy.tag = savedbuffgroups.debuffEntry(kind, row.sprite), tag
      out[#out + 1] = copy
    end
  end
  return out
end

-- The src/options/iconstrip icons of the bar called name. row is its src/data/aurarows entry, or nil for an added one.
function bufficons.create(ctx, name, row)
  local saved = ctx.saved
  local icons = {}
  local kind, home = row and row.tracks, nil
  for _, each in ipairs(kind and HOMES[kind] or {}) do
    home = each.name == name and each.id or home
  end

  -- The kind entry's settings save under, and its icon or ability's key, which they save by.
  local function savedAs(entry)
    if kind ~= nil then
      return kind, entry
    end
    return savedauras.kindOf(entry)
  end

  function icons.list()
    if kind == nil then
      return saved.buffGroup(name).sprites
    end
    local lists = bufficons.lists(saved)
    return kind == "buffs" and lists[home] or lists[kind].tracked
  end

  function icons.name(entry)
    return bufficons.name(ctx, entry)
  end

  function icons.picture(entry)
    local art = saved.auraIcon(entry)
    return {
      icon = bufficons.sprite(ctx, entry),
      initials = "",
      background = art and art.background or saved.rowTile(name, "background", (savedAs(entry))),
    }
  end

  function icons.waits(entry, state)
    return showrules.reason(saved.auraRule(savedAs(entry)), state)
  end

  -- Puts entry on the bar, or takes it off, which hides one of a built-in bar.
  local function put(entry, on)
    if kind == nil then
      saved.setInBuffGroup(name, entry, on)
      ctx.changed()
    elseif kind == "buffs" then
      bufficons.setHome(ctx, kind, entry, on and home or "hidden")
    else
      bufficons.setHome(ctx, kind, entry, on)
    end
  end

  function icons.remove(entry)
    put(entry, false)
  end

  function icons.drop(entry, target)
    local list = icons.list()
    if kind ~= nil then
      local moved = auralists.drop(bufficons.lists(saved).order[kind], list, entry, target)
      if moved ~= nil then
        saved.setOrder(kind, moved.order)
      end
    else
      local order, action = { table.unpack(list) }, editor.dropAction(list, entry, target)
      if action ~= nil then
        local to = action.index or util.indexOf(order, action.other)
        local from = util.indexOf(order, entry)
        if action.op == "swap" then
          order[from], order[to] = order[to], entry
        else
          util.move(order, from, to)
        end
        saved.setBuffGroupOrder(name, order)
      end
    end
    ctx.changed()
  end

  function icons.find()
    local function held(found)
      return found.key or found.sprite
    end
    local function where(found)
      if kind ~= nil then
        local at = homeOf(ctx, kind, found.sprite)
        for _, each in ipairs(HOMES[kind]) do
          if each.id == at and each.name ~= nil and at ~= home then
            return "In " .. each.label
          end
        end
      end
    end
    return {
      title = kind == nil and "Add a buff or debuff" or kind == "buffs" and "Add a buff" or "Add a debuff",
      empty = "Find by name",
      groups = search.GROUPS,
      rows = kind and effects(ctx, kind) or everyEffect(ctx, icons.list()),
      about = function(found)
        local cause = found.cause and "From " .. found.cause
          or found.info
          or found.struct and ctx.describe(found.struct)
        local parts = { where(found) or found.tag }
        parts[#parts + 1] = cause and util.firstLine(cause)
        return table.concat(parts, ". ")
      end,
      picked = function(found)
        return util.indexOf(icons.list(), held(found)) ~= nil
      end,
      pick = function(found, on)
        -- A built-in bar has room for as many icons as it shows. The HUD builds an added bar's as it gets them.
        local why = on and kind == nil and ctx.noRoom(1)
        if why then
          return why
        end
        put(held(found), on)
      end,
    }
  end

  -- The row that moves entry's buff or debuff to another built-in bar.
  local function barRow(entry)
    local of, key = savedAs(entry)
    local function at()
      return homeOf(ctx, of, key)
    end
    return {
      kind = "pick",
      label = "Bar",
      choices = util.flat({ at() == nil and { label = "Not seen yet" }, HOMES[of] }),
      get = at,
      set = function(to)
        if to ~= nil then
          bufficons.setHome(ctx, of, key, to)
        end
      end,
    }
  end

  -- The rows for what one buff or debuff has of its own. A bar's settings go for the rest.
  function icons.sections(entry)
    local of, key = savedAs(entry)
    local timers = saved.auraTimers(name)
    local bars, pictured = timers.show == "bars", timers.show ~= "bars" or timers.icon
    local set = ctx.saves("setAuraIcon", entry)
    local function own(field)
      return (saved.auraIcon(entry) or tileicon.DEFAULT)[field]
    end
    local text = textrows.icon(bufficons.texts(ctx, name), function(id)
      return (own("labels") or {})[id]
    end, ctx.saves("setAuraIconLabel", entry))
    local background, border = table.unpack(tilelook.rows({
      follow = { background = INHERIT, border = INHERIT },
      get = own,
      above = function(field)
        return saved.rowTile(name, field, of)
      end,
      set = set,
    }))
    local expiring, flash = table.unpack(tilelook.alerts({
      follow = { alertBorder = INHERIT, alertFlash = INHERIT },
      get = own,
      above = function(field)
        local kept = row and row.kept or kind == nil and saved.keepsUp(entry)
        return alerts.of(field, kept, nil, saved.auraTimers(name), alerts.shared(saved.appearance()))
          or alerts.OFF[field]
      end,
      set = set,
    }))
    local fill = rows.over(function()
      return saved.auraColour(entry) or INHERIT.id
    end, function(_, value, unsaved)
      ctx.saves("setAuraColour", entry)(style.colourRgb(value), unsaved)
    end)
    -- A timer bar has a place for each of its texts, its name draws as its time does, and with no icon its stacks do.
    local placed = { placed = not bars }
    return {
      layout = { barRow(entry) },
      style = {
        rows.when(bars and timers.colourBy ~= "row", {
          fill.colour("Fill colour", nil, { INHERIT, table.unpack(style.COLOURS) }, function(value)
            return timerbars.rgb(value ~= INHERIT.id and value or timers.colour, "aura")
          end),
        }),
        rows.when(pictured, { background }),
        border,
      },
      text = {
        text.pick("Duration text", "Time", placed),
        text.pick("Stacks text", "Stacks", { placed = not bars, styled = pictured }),
        rows.when(not bars, { text.pick("Name text", "Name") }),
        text.name("Name", icons.name(entry), function()
          return own("text")
        end, function(typed)
          set("text", typed)
        end),
      },
      glows = { expiring, rows.when(pictured, { flash }) },
      visibility = {
        rows.weapon(function()
          return saved.auraRule(of, key)
        end, function(rule)
          saved.setAuraRule(of, key, rule)
          ctx.changed()
        end),
        of == "buffs" and (kind == nil or row.kept) and {
          kind = "tick",
          label = "Show when missing",
          get = function()
            return saved.keepsUp(key)
          end,
          set = ctx.saves("setKeepUp", key),
        },
      },
    }
  end

  return icons
end

return bufficons
