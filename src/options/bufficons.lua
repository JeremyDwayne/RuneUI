-- The icons of a bar of buffs or debuffs in the options window: which it holds, adding, moving and removing them, and
-- the settings a buff or debuff has of its own, which it keeps on every bar.
--
-- A bar is one of src/data/buffrows, or an added one, which holds buffs, debuffs and abilities, whose buffs it shows.
-- An entry is what a bar holds one as: its icon, an ability's key, or on an added bar a src/settings/savedbuffrows
-- debuff. Its effectKind is "buffs", or "player" or "target" for a debuff on the player or on the target.
local alerts = require("src/settings/alerts")
local bufflists = require("src/track/bufflists")
local editor = require("src/lib/editor")
local labels = require("src/settings/labels")
local presets = require("src/data/presets")
local rows = require("src/options/rows")
local savedbuffrows = require("src/settings/savedbuffrows")
local savedbuffs = require("src/settings/savedbuffs")
local search = require("src/options/search")
local showrules = require("src/track/showrules")
local style = require("src/settings/style")
local textrows = require("src/options/textrows")
local tileicon = require("src/settings/tileicon")
local tilelook = require("src/options/tilelook")
local timerbars = require("src/settings/timerbars")
local timerrows = require("src/options/timerrows")
local util = require("src/lib/util")

local bufficons = {}

local INHERIT = { id = "bar", label = "Inherit (Bar)" }
-- The built-in bars each effectKind can be on, by what src/settings/savedbuffs saves for it, a buff's category or
-- whether a debuff is tracked, with the bar's name.
local HOMES = {
  buffs = {
    { id = "combat", label = "Combat buffs", name = "combatBuffs" },
    { id = "upkeep", label = "Upkeep buffs", name = "upkeepBuffs" },
    { id = "hidden", label = "Hidden" },
  },
  player = { { id = true, label = "Player debuffs", name = "playerDebuffs" }, { id = false, label = "Hidden" } },
  target = { { id = true, label = "Target debuffs", name = "targetDebuffs" }, { id = false, label = "Hidden" } },
}
-- What src/data/catalog calls each effectKind, and what a found debuff says it is.
local CATALOG = { buffs = "buff", player = "debuff", target = "target" }
local TAGS = { player = "Debuff on you", target = "Debuff you inflict" }

-- src/track/bufflists' lists of what every built-in bar holds and hides, in the order they show.
function bufficons.lists(saved)
  local tracked = { target = saved.tracked("target"), player = saved.tracked("player") }
  return bufflists.build(saved.buffCategories(), tracked, saved.orders())
end

-- The home of the buff or debuff saved under key, its icon or an ability's key, or nil before its first showing.
local function homeOf(ctx, effectKind, key)
  local saved = ctx.saved
  for _, sprite in ipairs(type(key) == "string" and ctx.tracker.buffSprites(key) or { key }) do
    if effectKind ~= "buffs" then
      return bufflists.tracked(effectKind, saved.tracked(effectKind), sprite)
    end
    local category = saved.buffCategories()[tostring(sprite)]
    if category ~= nil then
      return category ~= "removed" and category or "hidden"
    end
  end
end

-- Puts the buff or debuff saved under key in home, under every icon the game can show it as.
function bufficons.setHome(ctx, effectKind, key, home)
  local saved = ctx.saved
  for _, sprite in ipairs(type(key) == "string" and ctx.tracker.buffSprites(key) or { key }) do
    if effectKind == "buffs" then
      saved.setBuffCategory(sprite, home)
    else
      saved.setTracked(effectKind, sprite, home)
    end
  end
  ctx.changed()
end

-- What the buff or debuff of effectKind saved under key, its icon or an ability's key, is called.
function bufficons.name(ctx, effectKind, key)
  local known = type(key) == "string" and ctx.ability(key) or ctx.buffInfo(key, effectKind)
  return known.name or "Unknown effect"
end

-- The picture of entry, an ability's for one that shows its buff, or nil.
function bufficons.sprite(ctx, entry)
  local _, key = savedbuffs.kindOf(entry)
  if type(key) == "string" then
    return ctx.ability(key).icon
  end
  return key
end

-- How big the icons of the bar called name are.
function bufficons.size(saved, name)
  local added = saved.addedBuffRow(name)
  if added ~= nil then
    return added.size
  end
  return saved.appearance()[name .. "Icon"]
end

-- The src/settings/labels setting the bar called name has for its text called id.
function bufficons.textSetting(saved, name, id)
  local added = saved.addedBuffRow(name)
  if added ~= nil then
    return added.labels[id]
  end
  return saved.appearance().labels[name .. id]
end

-- The src/options/textrows source for the texts on the icons of the bar called name.
function bufficons.texts(ctx, name)
  local saved = ctx.saved
  local set = ctx.saves("setBuffRowLabel", name)
  if saved.addedBuffRow(name) == nil then
    function set(id, ...)
      ctx.saves("setElementLabel")(name .. id, ...)
    end
  end
  return {
    appearance = saved.appearance(),
    get = function(id)
      return bufficons.textSetting(saved, name, id)
    end,
    set = set,
    points = function(id, step)
      if id == "Time" then
        return labels.timePoints({ size = "hud" }, { step = step }, bufficons.size(saved, name))
      end
      return style.ROLES.small + step
    end,
    onIcon = true,
  }
end

-- Every buff or debuff of effectKind: what the game lists, what the player has met, and for buffs what can be worn, as
-- a pocket item shows on the buff bar as itself.
local function everyOf(ctx, effectKind)
  local saved, seen, listed = ctx.saved, {}, {}
  for key in pairs(effectKind == "buffs" and saved.buffCategories() or saved.tracked(effectKind)) do
    seen[#seen + 1] = tonumber(key)
  end
  table.sort(seen)
  local found = search.withSeen(ctx.catalog, CATALOG[effectKind], seen, function(sprite)
    return ctx.buffInfo(sprite, effectKind)
  end)
  for _, row in ipairs(found) do
    listed[row.sprite] = true
  end
  for _, row in ipairs(effectKind == "buffs" and ctx.items.rows() or {}) do
    if not listed[row.sprite] then
      found[#found + 1] = row
    end
  end
  return found
end

-- What an added bar that holds entries can also hold: abilities by key, whose buff shows under whatever icon the game
-- gives it, then every other buff, and every debuff by its entry.
local function everything(ctx, entries)
  local keys, out, byIcon = { table.unpack(presets.DAMAGE_REDUCTION) }, {}, {}
  for _, entry in ipairs(entries) do
    local _, key = savedbuffs.kindOf(entry)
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
  for _, row in ipairs(everyOf(ctx, "buffs")) do
    if not byIcon[row.sprite] then
      out[#out + 1] = row
    end
  end
  for effectKind, tag in pairs(TAGS) do
    for _, row in ipairs(everyOf(ctx, effectKind)) do
      local copy = util.copy(row)
      copy.key, copy.tag = savedbuffrows.debuffEntry(effectKind, row.sprite), tag
      out[#out + 1] = copy
    end
  end
  return out
end

-- The src/options/iconstrip icons of the bar called name. def is its src/data/buffrows entry, or nil for an added one.
function bufficons.create(ctx, name, def)
  local saved = ctx.saved
  local icons = {}
  -- The effectKind a built-in bar holds, and the home that puts one on it. An added bar holds any, and has neither.
  local holds, home = def and def.tracks, nil
  for _, each in ipairs(holds and HOMES[holds] or {}) do
    if each.name == name then
      home = each.id
    end
  end

  -- The effectKind and the key entry's settings are saved under.
  local function savedAs(entry)
    if holds ~= nil then
      return holds, entry
    end
    return savedbuffs.kindOf(entry)
  end

  function icons.list()
    if holds == nil then
      return saved.addedBuffRow(name).sprites
    end
    local lists = bufficons.lists(saved)
    return holds == "buffs" and lists[home] or lists[holds].tracked
  end

  function icons.name(entry)
    return bufficons.name(ctx, savedAs(entry))
  end

  function icons.picture(entry)
    local art = saved.buffIcon(entry)
    return {
      icon = bufficons.sprite(ctx, entry),
      initials = "",
      background = art and art.background or saved.rowTile(name, "background", (savedAs(entry))),
    }
  end

  function icons.waits(entry, state)
    return showrules.reason(saved.buffRule(savedAs(entry)), state)
  end

  -- Puts entry on the bar, or takes it off, which hides one of a built-in bar.
  local function put(entry, on)
    if holds == nil then
      saved.setInBuffRow(name, entry, on)
      ctx.changed()
    elseif holds == "buffs" then
      bufficons.setHome(ctx, holds, entry, on and home or "hidden")
    else
      bufficons.setHome(ctx, holds, entry, on)
    end
  end

  function icons.remove(entry)
    put(entry, false)
  end

  function icons.drop(entry, target)
    local list = icons.list()
    if holds ~= nil then
      local moved = bufflists.drop(bufficons.lists(saved).order[holds], list, entry, target)
      if moved ~= nil then
        saved.setOrder(holds, moved.order)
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
        saved.setBuffRowOrder(name, order)
      end
    end
    ctx.changed()
  end

  function icons.find()
    local function entryOf(found)
      return found.key or found.sprite
    end
    -- The other built-in bar one that was found is on, in words, or nil.
    local function where(found)
      if holds ~= nil then
        local now = homeOf(ctx, holds, found.sprite)
        for _, each in ipairs(HOMES[holds]) do
          if each.id == now and each.name ~= nil and now ~= home then
            return "In " .. each.label
          end
        end
      end
    end
    return {
      title = holds == nil and "Add a buff or debuff" or holds == "buffs" and "Add a buff" or "Add a debuff",
      empty = "Find by name",
      groups = search.GROUPS,
      rows = holds and everyOf(ctx, holds) or everything(ctx, icons.list()),
      about = function(found)
        local cause = found.cause and "From " .. found.cause
          or found.info
          or found.struct and ctx.describe(found.struct)
        local parts = { where(found) or found.tag }
        if cause then
          parts[#parts + 1] = util.firstLine(cause)
        end
        return table.concat(parts, ". ")
      end,
      picked = function(found)
        return util.indexOf(icons.list(), entryOf(found)) ~= nil
      end,
      pick = function(found, on)
        -- A built-in bar has room for as many icons as it shows. The HUD builds an added bar's as it gets them.
        local why = on and holds == nil and ctx.noRoom(1)
        if why then
          return why
        end
        put(entryOf(found), on)
      end,
    }
  end

  -- The row that moves entry's buff or debuff to another built-in bar.
  local function barRow(entry)
    local effectKind, key = savedAs(entry)
    local function homeNow()
      return homeOf(ctx, effectKind, key)
    end
    return {
      kind = "pick",
      label = "Bar",
      choices = util.flat({ homeNow() == nil and { label = "Not seen yet" }, HOMES[effectKind] }),
      get = homeNow,
      set = function(to)
        if to ~= nil then
          bufficons.setHome(ctx, effectKind, key, to)
        end
      end,
      raw = false,
    }
  end

  -- The rows for what one buff or debuff has of its own. A bar's settings go for the rest.
  function icons.sections(entry)
    local effectKind, key = savedAs(entry)
    local timers = saved.buffTimers(name)
    local asIcons = timers.show ~= "bars"
    local pictured = asIcons or timers.icon
    local textOptions, stacksOptions = timerrows.textOptions(timers)
    local set = ctx.saves("setBuffIcon", entry)
    local function own(field)
      return (saved.buffIcon(entry) or tileicon.DEFAULT)[field]
    end
    local text = textrows.icon(timerrows.named(bufficons.texts(ctx, name), timers, "Name", "Name"), function()
      return saved.buffIcon(entry)
    end, ctx.saves("setBuffIconLabel", entry))
    local background, border = table.unpack(tilelook.rows({
      follow = { background = INHERIT, border = INHERIT },
      onBar = not asIcons,
      get = own,
      above = function(field)
        return saved.rowTile(name, field, effectKind)
      end,
      set = set,
    }))
    local expiring, flash = table.unpack(tilelook.alerts({
      follow = { alertBorder = INHERIT, alertFlash = INHERIT },
      get = own,
      above = function(field)
        local kept = def and def.kept or holds == nil and saved.keepsUp(entry)
        return alerts.of(field, kept, nil, saved.buffTimers(name), alerts.shared(saved.appearance()))
          or alerts.OFF[field]
      end,
      set = set,
    }))
    local fill = rows.over(function()
      return saved.buffColour(entry) or INHERIT.id
    end, function(_, value, unsaved)
      ctx.saves("setBuffColour", entry)(style.colourRgb(value), unsaved)
    end)
    return {
      layout = { barRow(entry) },
      style = {
        rows.when("Colour by", not asIcons and timers.colourBy ~= "row", {
          fill.colour("Fill colour", nil, { INHERIT, table.unpack(style.COLOURS) }, function(value)
            return timerbars.rgb(value ~= INHERIT.id and value or timers.colour, "buff")
          end),
        }),
        rows.when("Show icon", pictured, { background }),
        border,
      },
      text = {
        text.pick("Duration text", "Time", textOptions),
        text.pick("Stacks text", "Stacks", stacksOptions),
        rows.when("Display mode", asIcons, { text.pick("Name text", "Name") }),
        rows.when("Name text", asIcons or timers.name, {
          text.name("Name", icons.name(entry), function()
            return own("text")
          end, function(typed)
            set("text", typed)
          end),
        }),
      },
      glows = { expiring, rows.when("Show icon", pictured, { flash }) },
      visibility = {
        rows.weapon(function()
          return saved.buffRule(effectKind, key)
        end, function(rule)
          saved.setBuffRule(effectKind, key, rule)
          ctx.changed()
        end),
        effectKind == "buffs" and (holds == nil or def.kept) and {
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
