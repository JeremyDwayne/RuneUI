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
local pictures = require("src/options/pictures")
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

local INHERIT = rows.INHERIT_BAR
-- The built-in bars each effectKind can be on, by name, each with home, what src/settings/savedbuffs saves for one on
-- it: a buff's category or whether a debuff is tracked. HIDDEN has the home of one on none of them.
local BARS = {
  buffs = {
    { id = "combatBuffs", label = "Combat buffs", home = "combat" },
    { id = "upkeepBuffs", label = "Upkeep buffs", home = "upkeep" },
  },
  player = { { id = "playerDebuffs", label = "Player debuffs", home = true } },
  target = { { id = "targetDebuffs", label = "Target debuffs", home = true } },
}
local HIDDEN = { id = "hidden", label = "Hidden", home = { buffs = "hidden", player = false, target = false } }
-- What src/data/catalog calls each effectKind, and what a found debuff says it is.
local CATALOG = { buffs = "buff", player = "debuff", target = "target" }
local TAGS = { player = "Debuff on you", target = "Debuff you inflict" }

-- src/track/bufflists' lists of what every built-in bar holds and hides, in the order they show.
function bufficons.lists(saved)
  local tracked = { target = saved.tracked("target"), player = saved.tracked("player") }
  return bufflists.build(saved.buffCategories(), tracked, saved.orders())
end

-- The home of one of effectKind on the built-in bar called name, or for any other name that of a hidden one.
local function homeOn(effectKind, name)
  for _, bar in ipairs(BARS[effectKind]) do
    if bar.id == name then
      return bar.home
    end
  end
  return HIDDEN.home[effectKind]
end

-- Puts the buff or debuff saved under key in home, under every icon the game can show it as. ctx.changed() is the
-- caller's to run.
function bufficons.setHome(ctx, effectKind, key, home)
  local saved = ctx.saved
  for _, sprite in ipairs(type(key) == "string" and ctx.tracker.buffSprites(key) or { key }) do
    if effectKind == "buffs" then
      saved.setBuffCategory(sprite, home)
    else
      saved.setTracked(effectKind, sprite, home)
    end
  end
end

-- Puts the same on the bar called name, or takes it off, which hides one of a built-in bar.
local function put(ctx, name, effectKind, key, on)
  if ctx.saved.addedBuffRow(name) == nil then
    bufficons.setHome(ctx, effectKind, key, homeOn(effectKind, on and name))
    return
  end
  local entry = effectKind == "buffs" and key or savedbuffrows.debuffEntry(effectKind, key)
  ctx.saved.setInBuffRow(name, entry, on)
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

-- The src/options/textrows source for the texts on the icons of the bar called name, or for "targetPlate" of the
-- debuffs on the target's nameplate.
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

-- src/options/textrows' makers of rows for the texts of entry, an icon on the bar called name.
local function iconTexts(ctx, name, entry)
  local saved = ctx.saved
  return textrows.icon(timerrows.named(bufficons.texts(ctx, name), saved.buffTimers(name), "Name", "Name"), function()
    return saved.buffIcon(entry)
  end, ctx.saves("setBuffIconLabel", entry))
end

-- The field for the player's own name for entry, called named, which every bar it is on shows. name is a bar's, and
-- elsewhere is as textrows.icon's name takes it.
function bufficons.nameRow(ctx, name, entry, named, elsewhere)
  local save = ctx.saves("setBuffIcon", entry)
  return iconTexts(ctx, name, entry).name("Name", named, function()
    return (ctx.saved.buffIcon(entry) or tileicon.DEFAULT).text
  end, function(typed)
    save("text", typed)
  end, elsewhere)
end

-- Every buff or debuff of effectKind: what the game lists and what the player has met.
local function everyOf(ctx, effectKind)
  local saved, seen = ctx.saved, {}
  for key in pairs(effectKind == "buffs" and saved.buffCategories() or saved.tracked(effectKind)) do
    seen[#seen + 1] = tonumber(key)
  end
  table.sort(seen)
  return search.withSeen(ctx.catalog, CATALOG[effectKind], seen, function(sprite)
    return ctx.buffInfo(sprite, effectKind)
  end)
end

-- What src/options/finder's more takes to add each item that can be worn and that listed lacks, as a pocket item shows
-- on the buff bar as itself.
local function wearables(ctx, listed)
  local has = {}
  for _, row in ipairs(listed) do
    has[row.sprite] = true
  end
  return function(query)
    local found = {}
    for _, row in ipairs(ctx.items.find(query, search.MOST_ITEMS, true)) do
      if not has[row.sprite] then
        found[#found + 1] = row
      end
    end
    return found
  end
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
  -- The effectKind a built-in bar holds. An added bar holds any, and has none.
  local holds = def and def.tracks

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
    return holds == "buffs" and lists[homeOn(holds, name)] or lists[holds].tracked
  end

  function icons.name(entry)
    return bufficons.name(ctx, savedAs(entry))
  end

  function icons.picture(entry)
    local art = saved.buffIcon(entry)
    return {
      icon = art and art.icon or bufficons.sprite(ctx, entry),
      initials = "",
      background = art and art.background or saved.rowTile(name, "background", (savedAs(entry))),
    }
  end

  function icons.waits(entry, state)
    return showrules.reason(saved.buffRule(savedAs(entry)), state)
  end

  function icons.remove(entry)
    local effectKind, key = savedAs(entry)
    put(ctx, name, effectKind, key, false)
    ctx.changed()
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
    -- The other built-in bar of buffs one that was found is on, in words, or nil.
    local function where(found)
      local now = holds == "buffs" and saved.buffCategories()[tostring(found.sprite)]
      for _, bar in ipairs(BARS.buffs) do
        if bar.home == now and bar.id ~= name then
          return "In " .. bar.label
        end
      end
    end
    local listed = holds and everyOf(ctx, holds) or everything(ctx, icons.list())
    local buffs = holds == nil or holds == "buffs"
    return {
      title = holds == nil and "Add a buff or debuff" or holds == "buffs" and "Add a buff" or "Add a debuff",
      empty = "Find by name",
      groups = search.GROUPS,
      rows = listed,
      more = buffs and wearables(ctx, listed) or nil,
      reading = buffs and ctx.readingItems or nil,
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
        local effectKind, key = savedAs(entryOf(found))
        put(ctx, name, effectKind, key, on)
        ctx.changed()
      end,
    }
  end

  -- The row that moves entry to another bar, built in or added, or hides it.
  local function barRow(entry)
    local effectKind, key = savedAs(entry)
    local added = {}
    for i, each in ipairs(saved.addedBuffRowNames()) do
      added[i] = { id = each, label = saved.addedBuffRow(each).title }
    end
    return rows.bar(ctx, name, util.flat({ BARS[effectKind], added, HIDDEN }), function(from, to)
      local why = saved.addedBuffRow(to) ~= nil and ctx.noRoom(1)
      if why then
        return why
      end
      put(ctx, from, effectKind, key, false)
      put(ctx, to, effectKind, key, true)
    end)
  end

  -- The rows for what one buff or debuff has of its own. A bar's settings go for the rest.
  function icons.sections(entry)
    local effectKind, key = savedAs(entry)
    local timers = saved.buffTimers(name)
    local asIcons = timers.show ~= "bars"
    local pictured = asIcons or timers.icon
    local textOptions, stacksOptions, nameOptions = timerrows.textOptions(timers)
    local set = ctx.saves("setBuffIcon", entry)
    local function own(field)
      return (saved.buffIcon(entry) or tileicon.DEFAULT)[field]
    end
    local text = iconTexts(ctx, name, entry)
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
        rows.when("Show icon", pictured, { pictures.row(ctx, own, set), background }),
        border,
      },
      text = {
        text.pick("Duration text", "Time", textOptions),
        text.pick("Stacks text", "Stacks", stacksOptions),
        rows.when("Display mode", asIcons, { text.pick("Name text", "Name", nameOptions) }),
        rows.when("Name text", asIcons or timers.name, {
          bufficons.nameRow(ctx, name, entry, icons.name(entry)),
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
