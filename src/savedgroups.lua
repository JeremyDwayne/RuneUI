-- Saved cooldown bars: each bar's title, look, labels, how its icons show a running buff, whether it shows as
-- src/timerbars bars and its show rule, its
-- ability list per combat style or shared, the tile colours every bar follows until it has its own, and the name and
-- icon learned for each ability. Each bar is saved under a key of its own, "bar/" and its name, and the "bars" key
-- lists the added ones with the tile colours for every bar, the specials used from an Essence of Finality and the
-- icons changed. Pure: reads and writes go through a store with get(key),
-- set(key, table) and delete(key), so specs use a fake.
local buffmatch = require("src/buffmatch")
local labels = require("src/labels")
local presets = require("src/presets")
local showrules = require("src/showrules")
local tileicon = require("src/tileicon")
local timerbars = require("src/timerbars")
local util = require("src/util")

local savedgroups = {}

-- Counts every change to the bars and every load of them, so a version from another profile never matches.
local version = 0

local whole = util.whole
local indexOf = util.indexOf

-- Combat styles a cooldown bar keeps a separate ability list for, and the directions a bar grows in.
savedgroups.STYLES = showrules.STYLES
-- The hands a per-style bar can keep a style's own list for, beside the list it shows with any hands.
savedgroups.HANDS = { "two", "dual" }

-- The id of style's list for hands: its own for "two" or "dual", else the style's.
function savedgroups.listId(style, hands)
  return (hands == "two" or hands == "dual") and style .. "." .. hands or style
end
savedgroups.GROWS = { "up", "down", "left", "right" }
-- Which of a bar's abilities show: all of them, those ready to use or those on cooldown.
savedgroups.ABILITIES = {
  { id = "all", label = "All" },
  { id = "ready", label = "Ready" },
  { id = "cooling", label = "On cooldown" },
}
-- The ranges of a bar's icon size, icons per row, spacing and cooling opacity in percent, and its title length.
savedgroups.SIZE_MIN = 24
savedgroups.SIZE_MAX = 56
savedgroups.PER_ROW_MAX = 40
savedgroups.GAP_MAX = 20
local TITLE_MAX = 20
-- The store key of the added bars' names, and what a bar's name follows in its own key.
savedgroups.INDEX = "bars"
savedgroups.PREFIX = "bar/"
-- Built-in cooldown bars in list order, with their default title and display settings. A shared bar
-- shows one ability list with every style; the others keep one list per style.
savedgroups.GROUPS = {
  { name = "major", title = "Major", size = 35, perRow = 7, grow = "down", shared = false },
  { name = "rotation", title = "Rotation", size = 40, perRow = 9, grow = "down", shared = false },
  { name = "utility", title = "Utility", size = 30, perRow = 8, grow = "down", shared = true },
}
-- The added bars a new install starts with: the defensive abilities, and the conjures with a necromancy weapon.
local DEFENSIVES = { name = "custom1", title = "Defensives", size = 30, perRow = 10, grow = "down", shared = true }
local CONJURES = { name = "custom2", title = "Conjures", size = 40, perRow = 8, grow = "down", shared = true }
-- The labels a bar's tiles draw, in the order its Labels tab lists them, each with its default setting. A bar saved
-- before labels had settings kept whether it showed some of them under legacy.
local function label(id, title, place, on, legacy)
  return {
    id = id,
    label = title,
    legacy = legacy,
    default = { on = on, place = place, x = 0, y = 0, size = "hud", colour = "hud" },
  }
end
savedgroups.LABELS = {
  label("buff", "Buff time", 5, true),
  label("seconds", "Cooldown", 5, true, "seconds"),
  label("keybind", "Keybind", 3, true, "keybinds"),
  label("count", "Charges and stacks", 7, true),
  label("name", "Ability name", 8, false),
  label("itemName", "Item name", 8, true),
}
-- Each label's default setting by id.
local LABEL_DEFAULTS = {}
for _, def in ipairs(savedgroups.LABELS) do
  LABEL_DEFAULTS[def.id] = def.default
end
-- How an icon shows its ability's running buff: its time large in the running buff highlight's colour, with the
-- highlight's border or over a bar that empties as it runs, or not at all.
savedgroups.BUFF_STYLES = {
  { id = "large", label = "Time and border" },
  { id = "bar", label = "Time and bar" },
  { id = "off", label = "Off" },
}
-- Tile colours: a bar's "all" follows the colour for every bar, whose "default" is the one here.
savedgroups.TILE_COLOURS = { background = tileicon.BACKGROUND, border = 0x000000 }
local TILE_FIELDS = { "background", "border" }

-- value when it is a 0xRRGGBB colour or keyword, or nil.
local function colourOr(keyword, value)
  if value == keyword then
    return value
  end
  local rgb = math.tointeger(value)
  return type(value) == "number" and rgb and rgb >= 0 and rgb <= 0xFFFFFF and rgb or nil
end

-- The rgb of a bar's tile colour field, from the bar's own colour, all, the colour for every bar, or the default.
function savedgroups.tileRgb(group, all, field)
  local own = group[field]
  if type(own) == "number" then
    return own
  end
  local every = all and all[field]
  return type(every) == "number" and every or savedgroups.TILE_COLOURS[field]
end

-- The list a per-style group shows before any combat style is known.
local NO_KEYS = {}

-- The ability keys in a saved list, each kept once, in order.
local function stringsOnly(list)
  local out = {}
  if type(list) ~= "table" then
    return out
  end
  for _, key in ipairs(list) do
    if type(key) == "string" and indexOf(out, key) == nil then
      out[#out + 1] = key
    end
  end
  return out
end

local function isGrow(value)
  return indexOf(savedgroups.GROWS, value) ~= nil
end

-- value cut to TITLE_MAX characters without surrounding spaces, or nil when that leaves nothing.
local function title(value)
  if type(value) ~= "string" then
    return nil
  end
  local cut = value:sub(1, TITLE_MAX):match("^%s*(.-)%s*$")
  if cut ~= "" then
    return cut
  end
end

-- A number clamped from low to high as a setting holds it, or nil when value is not a number.
local function inRange(value, low, high)
  if type(value) == "number" then
    return whole(clamp(value, low, high))
  end
end

local function isBoolean(value)
  if type(value) == "boolean" then
    return value
  end
end

-- Each setting's check, taking a stored or chosen value and returning it as the bar holds it, or nil when it is not
-- one: a title cut to TITLE_MAX characters and trimmed, numbers clamped to their ranges, rule a src/showrules rule,
-- abilities an ABILITIES id, grow one of GROWS, buffStyle a BUFF_STYLES id, and the rest booleans. buffRow says
-- whether the buff rows still show a buff while one of the bar's icons shows its time, targetTime whether an icon shows
-- the time its ability's debuff has left on the target, and warn whether an icon marks an effect kept up that is
-- missing or running out.
local SETTINGS = {
  title = title,
  size = function(value)
    return inRange(value, savedgroups.SIZE_MIN, savedgroups.SIZE_MAX)
  end,
  perRow = function(value)
    return inRange(value, 1, savedgroups.PER_ROW_MAX)
  end,
  gap = function(value)
    return inRange(value, 0, savedgroups.GAP_MAX)
  end,
  grow = function(value)
    if isGrow(value) then
      return value
    end
  end,
  shared = isBoolean,
  cooling = function(value)
    return inRange(value, 0, 100)
  end,
  rule = showrules.read,
  abilities = function(value)
    for _, choice in ipairs(savedgroups.ABILITIES) do
      if choice.id == value then
        return value
      end
    end
  end,
  readyBorder = isBoolean,
  readyFlash = isBoolean,
  buffStyle = function(value)
    for _, choice in ipairs(savedgroups.BUFF_STYLES) do
      if choice.id == value then
        return value
      end
    end
  end,
  buffRow = isBoolean,
  targetTime = isBoolean,
  warn = isBoolean,
  background = function(value)
    return colourOr("all", value)
  end,
  border = function(value)
    return colourOr("all", value)
  end,
}
-- The settings every bar starts with, beside its title, size, icons per row, grow and shared.
local COMMON = {
  gap = 2,
  cooling = 38,
  abilities = "all",
  readyBorder = false,
  readyFlash = false,
  buffStyle = "large",
  buffRow = false,
  targetTime = true,
  warn = true,
  background = "all",
  border = "all",
}

-- Each of a bar's src/labels settings by LABELS id, from saved, a stored bar or nil.
local function readLabels(saved)
  local own = type(saved.labels) == "table" and saved.labels or {}
  local out = {}
  for _, def in ipairs(savedgroups.LABELS) do
    local default = def.default
    if def.legacy ~= nil and type(saved[def.legacy]) == "boolean" then
      default = labels.read({ on = saved[def.legacy] }, default)
    end
    out[def.id] = labels.read(own[def.id], default)
  end
  return out
end

-- A bar's record from saved, a stored table or nil, with default's or COMMON's value for anything missing or
-- malformed: every SETTINGS field, labels, timers, its src/timerbars record, keys and styles = { [list] = { key } },
-- a list for each style and one for each style and savedgroups.HANDS, by savedgroups.listId. keys is the shared list.
local function readGroup(saved, default)
  saved = type(saved) == "table" and saved or {}
  local styles = type(saved.styles) == "table" and saved.styles or {}
  local group =
    { keys = stringsOnly(saved.keys), styles = {}, labels = readLabels(saved), timers = timerbars.read(saved.timers) }
  for field, check in pairs(SETTINGS) do
    local value = check(saved[field])
    if value == nil then
      value = default[field]
    end
    if value == nil then
      value = COMMON[field]
    end
    group[field] = value
  end
  for _, style in ipairs(savedgroups.STYLES) do
    group.styles[style] = stringsOnly(styles[style])
    for _, hands in ipairs(savedgroups.HANDS) do
      local id = savedgroups.listId(style, hands)
      group.styles[id] = stringsOnly(styles[id])
    end
  end
  return group
end

-- Whether one of a bar's lists holds an ability with a debuff in src/buffmatch.
local function holdsDebuff(group)
  local lists = { group.keys }
  for _, list in pairs(group.styles) do
    lists[#lists + 1] = list
  end
  for _, list in ipairs(lists) do
    for _, key in ipairs(list) do
      if buffmatch.DEBUFFS[key] ~= nil then
        return true
      end
    end
  end
  return false
end

-- The number in an added bar's name, such as 7 for "custom7", or nil for any other name.
function savedgroups.customNumber(name)
  return type(name) == "string" and math.tointeger(tonumber(name:match("^custom(%d+)$"))) or nil
end

-- An added bar's title and settings to start with.
local function customDefault(name)
  local number = savedgroups.customNumber(name)
  return { title = "Bar " .. number, size = 36, perRow = 8, grow = "down", shared = true }
end

-- The record of a bar with settings, and an added bar's default for each one left out.
function savedgroups.bar(settings)
  return readGroup(settings, customDefault("custom1"))
end

-- The names of every bar store holds, or with added those names in place of the saved ones: the built-in ones, then
-- the added ones in saved order.
function savedgroups.saved(store, added)
  local names = {}
  for _, default in ipairs(savedgroups.GROUPS) do
    names[#names + 1] = default.name
  end
  local index = store.get(savedgroups.INDEX)
  local saved = added or type(index) == "table" and type(index.names) == "table" and index.names or {}
  for _, name in ipairs(saved) do
    if savedgroups.customNumber(name) ~= nil and indexOf(names, name) == nil then
      names[#names + 1] = name
    end
  end
  return names
end

-- The bars a new install starts with: the built-in ones holding their src/presets lists, Defensives and Conjures.
local function presetGroups()
  local groups = {}
  for _, default in ipairs(savedgroups.GROUPS) do
    groups[default.name] = readGroup(nil, default)
  end
  for style, lists in pairs(presets.STYLES) do
    for name, keys in pairs(lists) do
      groups[name].styles[style] = { table.unpack(keys) }
    end
  end
  groups.utility.keys = { table.unpack(presets.UTILITY) }
  groups[DEFENSIVES.name] = readGroup({ keys = presets.DEFENSIVES }, DEFENSIVES)
  local necromancy = { styles = { necromancy = true } }
  groups[CONJURES.name] = readGroup({ keys = presets.CONJURES, rule = necromancy }, CONJURES)
  return groups, { DEFENSIVES.name, CONJURES.name }
end

-- The list order of the bars names holds: a saved order of those same names, or names as they are.
local function readOrder(saved, names)
  if type(saved) ~= "table" or #saved ~= #names then
    return { table.unpack(names) }
  end
  for _, name in ipairs(names) do
    if indexOf(saved, name) == nil then
      return { table.unpack(names) }
    end
  end
  return { table.unpack(saved) }
end

-- { [name] = record } of the bars store holds, the added ones' names in order, whether any were saved, and every
-- bar's name in list order.
local function readGroups(store)
  local index = store.get(savedgroups.INDEX)
  if type(index) ~= "table" then
    local groups, added = presetGroups()
    return groups, added, false, readOrder(nil, savedgroups.saved(store, added))
  end
  local groups, added = {}, {}
  for i, name in ipairs(savedgroups.saved(store)) do
    local default = savedgroups.GROUPS[i]
    groups[name] = readGroup(store.get(savedgroups.PREFIX .. name), default or customDefault(name))
    if default == nil then
      added[#added + 1] = name
    end
  end
  return groups, added, true, readOrder(index.order, savedgroups.saved(store))
end

local ESSENCE_KEY = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
local ESSENCE = presets.INFO[ESSENCE_KEY]

-- Saved names and icons by ability key. A stored special saved under the Essence of Finality's name is left
-- out, as the amulet has its own key, and so is a weapon special's, which took the shared special attack icon.
local function readKnown(saved)
  local known = {}
  if type(saved) ~= "table" then
    return known
  end
  for key, info in pairs(saved) do
    local stale = type(info) == "table" and info.name == ESSENCE.name and key ~= ESSENCE_KEY
      or type(key) == "string" and key:sub(1, 7) == "WEAPON_"
    if type(key) == "string" and type(info) == "table" and not stale then
      local icon = type(info.icon) == "number" and whole(info.icon) or nil
      known[key] = { name = type(info.name) == "string" and info.name or nil, icon = icon }
    end
  end
  return known
end

-- Loads the bars and known abilities from store, dropping malformed values.
function savedgroups.load(store)
  local groups, added, stored, order = readGroups(store)
  local known = readKnown(store.get("known"))
  local savedIndex = store.get(savedgroups.INDEX)
  local all = {}
  for _, field in ipairs(TILE_FIELDS) do
    all[field] = colourOr("default", type(savedIndex) == "table" and savedIndex[field]) or "default"
  end
  -- The weapon specials used from an Essence of Finality.
  local essence = stringsOnly(type(savedIndex) == "table" and savedIndex.essence)
  -- How the player changed abilities' icons, src/tileicon records by key.
  local icons = {}
  for key, art in pairs(type(savedIndex) == "table" and type(savedIndex.icons) == "table" and savedIndex.icons or {}) do
    icons[key] = type(key) == "string" and tileicon.read(art) or nil
  end
  version = version + 1

  -- Saves the added bars' names, the tile colours for every bar, the specials used from an Essence of Finality and the
  -- changed icons.
  local function saveIndex()
    store.set(savedgroups.INDEX, {
      names = added,
      order = order,
      background = all.background,
      border = all.border,
      essence = essence,
      icons = icons,
    })
  end

  -- Saves the bars named, or every bar the first time anything is saved.
  local function save(...)
    version = version + 1
    local names = { ... }
    if not stored then
      stored = true
      names = {}
      for name in pairs(groups) do
        names[#names + 1] = name
      end
      saveIndex()
    end
    for _, name in ipairs(names) do
      local out = labels.saving(groups[name], LABEL_DEFAULTS)
      out.timers = timerbars.saving(groups[name].timers)
      -- A hands list left empty shows the style's, so it is not saved.
      out.styles = {}
      for id, list in pairs(groups[name].styles) do
        if #list > 0 or not id:find(".", 1, true) then
          out.styles[id] = list
        end
      end
      store.set(savedgroups.PREFIX .. name, out)
    end
  end

  -- The list of name's bar that shows with style: its shared list, or style's own.
  local function listFor(name, style)
    local group = groups[name]
    return group.shared and group.keys or group.styles[style]
  end

  -- Adds group as a new bar after every other and returns its name.
  local function addNew(group)
    local number = 0
    for _, name in ipairs(added) do
      number = math.max(number, savedgroups.customNumber(name))
    end
    local name = "custom" .. number + 1
    groups[name] = group or readGroup(nil, customDefault(name))
    added[#added + 1] = name
    order[#order + 1] = name
    saveIndex()
    save(name)
    return name
  end

  local s = {}
  -- The bars, "all" for the tile colours of every bar and "icons" for the icons' own, holding a previewed value not yet
  -- saved.
  local previewed = {}

  -- The tile colours every bar follows until it has its own: { background, border }, each "default" or 0xRRGGBB.
  -- Read only.
  function s.tileColours()
    return all
  end

  -- Saves the tile colour field, "background" or "border", for every bar, "default" or 0xRRGGBB, or with preview
  -- shows it until the next save without saving it. Returns whether it changed or saved a previewed value.
  function s.setTileColour(field, value, preview)
    value = colourOr("default", value)
    if all[field] == nil or value == nil or value == all[field] and (preview or not previewed.all) then
      return false
    end
    all[field] = value
    version = version + 1
    previewed.all = preview or nil
    if not preview then
      if stored then
        saveIndex()
      else
        save()
      end
    end
    return true
  end

  -- A number that changes with every change to a bar and with every profile loaded, so callers rebuild what
  -- depends on the bars only after one.
  function s.groupsVersion()
    return version
  end

  -- Names of the bars in use, in the order the player put them in, a new one last.
  function s.groupNames()
    return { table.unpack(order) }
  end

  -- Moves name's bar to index in the list. Returns whether it moved.
  function s.moveGroup(name, index)
    local from = indexOf(order, name)
    index = from and whole(clamp(index, 1, #order))
    if from == nil or index == from then
      return false
    end
    table.remove(order, from)
    table.insert(order, index, name)
    saveIndex()
    save()
    return true
  end

  -- name's bar as its SETTINGS fields, or nil for one not in use. Read only.
  function s.group(name)
    return groups[name]
  end

  -- Saves one of name's settings as its SETTINGS check takes it, or with preview shows it until the next save without
  -- saving it. A value the check refuses changes nothing. Returns whether the setting changed or a previewed value
  -- saved, saving only then.
  function s.setGroup(name, field, value, preview)
    local group = groups[name]
    local check = SETTINGS[field]
    if group == nil or check == nil then
      return false
    end
    value = check(value)
    local same = value == group[field] or (field == "rule" and showrules.same(value, group.rule))
    if value == nil or same and (preview or not previewed[name]) then
      return false
    end
    group[field] = value
    if preview then
      previewed[name] = true
      version = version + 1
    else
      previewed[name] = nil
      save(name)
    end
    return true
  end

  -- Saves field of name's label id as src/labels checks it, or with preview shows it until the next save without
  -- saving it, as a colour drag does before its release. Returns whether it changed, or saved a previewed value.
  function s.setLabel(name, id, field, value, preview)
    local group = groups[name]
    local setting = group and group.labels[id]
    value = labels.check(field, value)
    if setting == nil or value == nil or value == setting[field] and (preview or not previewed[name]) then
      return false
    end
    setting[field] = value
    if preview then
      previewed[name] = true
      version = version + 1
    else
      previewed[name] = nil
      save(name)
    end
    return true
  end

  -- Saves field of name's src/timerbars record as src/timerbars checks it, or with preview shows it until the next
  -- save without saving it, as a colour drag does before its release. Returns whether it changed, or saved a previewed
  -- value.
  function s.setGroupTimer(name, field, value, preview)
    local group = groups[name]
    value = timerbars.check(field, value)
    if group == nil or value == nil or value == group.timers[field] and (preview or not previewed[name]) then
      return false
    end
    group.timers[field] = value
    if preview then
      previewed[name] = true
      version = version + 1
    else
      previewed[name] = nil
      save(name)
    end
    return true
  end

  -- Gives every other bar name's label settings and buff style, saving the bars that change.
  function s.copyLabels(name)
    local source = groups[name]
    for other, group in pairs(groups) do
      local same = group.buffStyle == source.buffStyle
      for id, setting in pairs(source.labels) do
        same = same and labels.same(setting, group.labels[id])
      end
      if not same then
        group.labels = readLabels({ labels = source.labels })
        group.buffStyle = source.buffStyle
        save(other)
      end
    end
  end

  -- Puts name's labels and buff style back to their defaults.
  function s.resetLabels(name)
    local group = groups[name]
    group.labels = readLabels({})
    group.buffStyle = COMMON.buffStyle
    save(name)
  end

  -- Adds an empty bar and returns its name.
  function s.addGroup()
    return addNew()
  end

  -- Adds a copy of name's bar, abilities and settings included, and returns its name.
  function s.duplicateGroup(name)
    local group = groups[name]
    local copy = readGroup(group, group)
    copy.title = title(group.title:sub(1, TITLE_MAX - 5) .. " copy")
    return addNew(copy)
  end

  -- Deletes an added bar with its abilities. Built-in bars stay. Returns whether it was deleted.
  function s.deleteGroup(name)
    local at = indexOf(added, name)
    if at == nil then
      return false
    end
    table.remove(added, at)
    table.remove(order, indexOf(order, name))
    groups[name] = nil
    saveIndex()
    store.delete(savedgroups.PREFIX .. name)
    save()
    return true
  end

  -- The keys name's group shows with style, empty for a per-style group while style is nil, or nil when name
  -- is not in use. Read only.
  function s.keys(name, style)
    local group = groups[name]
    if group == nil then
      return nil
    end
    if not group.shared and style == nil then
      return NO_KEYS
    end
    return listFor(name, style)
  end

  -- The keys name's bar shows with style and hands, as src/adapter.hands reads them: the style's list for those
  -- hands while it holds any, else the style's own. nil when name is not in use. Read only.
  function s.shownKeys(name, style, hands)
    local own = style ~= nil and s.keys(name, savedgroups.listId(style, hands))
    if own and #own > 0 then
      return own
    end
    return s.keys(name, style)
  end

  -- Whether a bar holds an ability whose debuff's time it shows, which needs the target read, worked out once for each
  -- change to the bars.
  local readsTarget, targetVersion = false, nil
  function s.groupsReadTarget()
    if targetVersion ~= version then
      targetVersion, readsTarget = version, false
      for _, group in pairs(groups) do
        readsTarget = readsTarget or group.targetTime and holdsDebuff(group)
      end
    end
    return readsTarget
  end

  -- Adds key to the end of name's list for style, leaving every other bar as it is. Returns false, changing nothing,
  -- when the list holds it already.
  function s.add(name, style, key)
    local list = listFor(name, style)
    if indexOf(list, key) ~= nil then
      return false
    end
    table.insert(list, key)
    save(name)
    return true
  end

  -- Takes key out of name's list for style, leaving every other bar as it is.
  function s.remove(name, style, key)
    local list = listFor(name, style)
    local at = indexOf(list, key)
    if at ~= nil then
      table.remove(list, at)
      save(name)
    end
  end

  -- Moves key to index within name's list for style.
  function s.move(key, name, style, index)
    local list = listFor(name, style)
    local from = indexOf(list, key)
    if from == nil then
      return
    end
    table.remove(list, from)
    table.insert(list, whole(clamp(index, 1, #list + 1)), key)
    save(name)
  end

  -- Swaps keys a and b within name's list for style.
  function s.swap(a, b, name, style)
    local list = listFor(name, style)
    local i = indexOf(list, a)
    local j = indexOf(list, b)
    if i == nil or j == nil then
      return
    end
    list[i], list[j] = b, a
    save(name)
  end

  -- Whether the weapon special with key is used from an Essence of Finality rather than from its weapon, on every bar.
  function s.fromEssence(key)
    return indexOf(essence, key) ~= nil
  end

  function s.setFromEssence(key, on)
    local at = indexOf(essence, key)
    if on == (at ~= nil) then
      return
    end
    if on then
      essence[#essence + 1] = key
    else
      table.remove(essence, at)
    end
    saveIndex()
    save()
  end

  -- How the player changed the icon of the ability with key on every bar, a src/tileicon record, or nil. Read only.
  function s.tileIcon(key)
    return icons[key]
  end

  -- Saves one field of the ability's src/tileicon record. A value its check refuses changes nothing.
  function s.setTileIcon(key, field, value)
    value = tileicon.check(field, value)
    local art = icons[key]
    if value ~= nil and value ~= (art and art[field]) then
      icons[key] = tileicon.with(art, field, value)
      saveIndex()
      save()
    end
  end

  -- Puts the ability's own icon back, whole and in place, on the background it has.
  function s.resetTileIcon(key)
    if icons[key] ~= nil then
      icons[key] = tileicon.read({ background = icons[key].background })
      saveIndex()
      save()
    end
  end

  -- Saves rgb, 0xRRGGBB, as the background of the ability's icon on every bar, or nil for each bar's own, or with
  -- preview shows it until the next save without saving it. Returns whether it changed or saved a previewed value.
  function s.setTileBackground(key, rgb, preview)
    local art = icons[key]
    rgb = tileicon.check("background", rgb)
    if rgb == (art and art.background) and (preview or not previewed.icons) then
      return false
    end
    icons[key] = tileicon.with(art, "background", rgb)
    version = version + 1
    previewed.icons = preview or nil
    if not preview then
      saveIndex()
      save()
    end
    return true
  end

  -- { [key] = { name, icon } } for every ability whose struct has been seen.
  function s.known()
    return known
  end

  -- Saves an ability's name and icon when either changed.
  function s.learn(key, name, icon)
    local info = known[key]
    if info ~= nil and info.name == name and info.icon == icon then
      return
    end
    known[key] = { name = name, icon = icon }
    store.set("known", known)
  end

  return s
end

return savedgroups
