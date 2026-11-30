-- Saved cooldown groups: each group's title and display settings, its ability list per combat style or shared,
-- and the name and icon learned for each ability. Pure: reads and writes go through a store with get(key) and
-- set(key, table), so specs use a fake.
local presets = require("src/presets")
local util = require("src/util")

local savedgroups = {}

local whole = util.whole
local clamp = util.clamp
local indexOf = util.indexOf

-- Combat styles a cooldown group keeps a separate ability list for, and the directions a group grows in.
savedgroups.STYLES = { "necromancy", "magic", "ranged", "melee" }
savedgroups.GROWS = { "up", "down", "left", "right" }
-- The most abilities one group list holds, the range of a group's icon size, and its title length.
savedgroups.MAX_GROUP_KEYS = 20
savedgroups.SIZE_MIN = 24
savedgroups.SIZE_MAX = 56
local TITLE_MAX = 20
-- Built-in cooldown groups in list order, with their default title and display settings. A shared group
-- shows one ability list with every style; the others keep one list per style.
savedgroups.GROUPS = {
  { name = "major", title = "Major", size = 35, perRow = 6, grow = "down", shared = false },
  { name = "rotation", title = "Rotation", size = 45, perRow = 6, grow = "down", shared = false },
  { name = "utility", title = "Utility", size = 30, perRow = 8, grow = "down", shared = true },
}
-- The first custom group a new install starts with, holding the defensive abilities.
local DEFENSIVES = { name = "custom1", title = "Defensives", size = 30, perRow = 8, grow = "down", shared = true }
-- Element names of the groups a player can add, in the order they fill.
savedgroups.CUSTOM_GROUPS = { "custom1", "custom2", "custom3", "custom4" }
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
    return clamp(whole(value), low, high)
  end
end

-- Each display setting's rule, taking a stored or chosen value and returning it as the group holds it, or nil
-- when it is not one: a title cut to TITLE_MAX characters and trimmed, size and perRow clamped to their
-- ranges, grow one of GROWS, and shared a boolean.
local SETTINGS = {
  title = title,
  size = function(value)
    return inRange(value, savedgroups.SIZE_MIN, savedgroups.SIZE_MAX)
  end,
  perRow = function(value)
    return inRange(value, 1, savedgroups.MAX_GROUP_KEYS)
  end,
  grow = function(value)
    if isGrow(value) then
      return value
    end
  end,
  shared = function(value)
    if type(value) == "boolean" then
      return value
    end
  end,
}

-- A group record from saved, a stored table or nil, with default's title and display settings for anything
-- missing or malformed: { title, size, perRow, grow, shared, keys, styles = { [style] = { key } } }. keys is
-- the shared list.
local function readGroup(saved, default)
  saved = type(saved) == "table" and saved or {}
  local styles = type(saved.styles) == "table" and saved.styles or {}
  local group = { keys = stringsOnly(saved.keys), styles = {} }
  for field, rule in pairs(SETTINGS) do
    local value = rule(saved[field])
    if value == nil then
      value = default[field]
    end
    group[field] = value
  end
  for _, style in ipairs(savedgroups.STYLES) do
    group.styles[style] = stringsOnly(styles[style])
  end
  return group
end

-- A new custom group's title and display settings.
local function customDefault(name)
  return { title = "Group " .. name:match("%d+$"), size = 36, perRow = 8, grow = "down", shared = true }
end

-- { [name] = group record } from the saved cooldownGroups. Every built-in group is present, and a custom one
-- only once added. With nothing saved, each group starts with its src/presets lists and the first custom group
-- holds the Defensives preset.
local function readCooldownGroups(saved)
  local stored = type(saved) == "table" and type(saved.groups) == "table" and saved.groups or nil
  local groups = {}
  for _, default in ipairs(savedgroups.GROUPS) do
    groups[default.name] = readGroup(stored and stored[default.name], default)
  end
  if stored == nil then
    for style, lists in pairs(presets.STYLES) do
      for name, keys in pairs(lists) do
        groups[name].styles[style] = { table.unpack(keys) }
      end
    end
    groups.utility.keys = { table.unpack(presets.UTILITY) }
    groups[DEFENSIVES.name] = readGroup({ keys = presets.DEFENSIVES }, DEFENSIVES)
    return groups
  end
  for _, name in ipairs(savedgroups.CUSTOM_GROUPS) do
    if type(stored[name]) == "table" then
      groups[name] = readGroup(stored[name], customDefault(name))
    end
  end
  return groups
end

local ESSENCE_KEY = "CONSTITUTION_ALCHEMICAL_HYDRIX_AMULET"
local ESSENCE = presets.INFO[ESSENCE_KEY]

-- Saved names and icons by ability key. A stored special saved under the Essence of Finality's name is left
-- out, as the amulet has its own key.
local function readKnown(saved)
  local known = {}
  if type(saved) ~= "table" then
    return known
  end
  for key, info in pairs(saved) do
    local stale = type(info) == "table" and info.name == ESSENCE.name and key ~= ESSENCE_KEY
    if type(key) == "string" and type(info) == "table" and not stale then
      local icon = type(info.icon) == "number" and whole(info.icon) or nil
      known[key] = { name = type(info.name) == "string" and info.name or nil, icon = icon }
    end
  end
  return known
end

-- Loads the groups and known abilities from store, dropping malformed values.
function savedgroups.load(store)
  local groups = readCooldownGroups(store.get("cooldownGroups"))
  local known = readKnown(store.get("known"))

  local function saveGroups()
    store.set("cooldownGroups", { groups = groups })
  end

  -- The list of name's group that shows with style: its shared list, or style's own.
  local function listFor(name, style)
    local group = groups[name]
    return group.shared and group.keys or group.styles[style]
  end

  -- Takes key out of every list that shows with style.
  local function removeKey(key, style)
    for name in pairs(groups) do
      local list = listFor(name, style)
      local i = indexOf(list, key)
      if i ~= nil then
        table.remove(list, i)
      end
    end
  end

  local s = {}

  -- Puts every group back to its src/presets lists and display settings, with Defensives the one custom group.
  function s.resetGroups()
    groups = readCooldownGroups(nil)
    saveGroups()
  end

  -- Names of the groups in use, built-in ones first, then custom ones in slot order.
  function s.groupNames()
    local names = {}
    for _, default in ipairs(savedgroups.GROUPS) do
      names[#names + 1] = default.name
    end
    for _, name in ipairs(savedgroups.CUSTOM_GROUPS) do
      if groups[name] ~= nil then
        names[#names + 1] = name
      end
    end
    return names
  end

  -- name's group as { title, size, perRow, grow, shared }, or nil for a custom group not in use. Read only.
  function s.group(name)
    return groups[name]
  end

  -- Saves one of name's display settings as its SETTINGS rule takes it. A value the rule refuses changes
  -- nothing. Returns whether the setting changed, saving only then.
  function s.setGroup(name, field, value)
    local group = groups[name]
    local rule = SETTINGS[field]
    if group == nil or rule == nil then
      return false
    end
    value = rule(value)
    if value == nil or value == group[field] then
      return false
    end
    group[field] = value
    saveGroups()
    return true
  end

  -- Adds a custom group in the first free slot and returns its name, or nil when all are in use.
  function s.addGroup()
    for _, name in ipairs(savedgroups.CUSTOM_GROUPS) do
      if groups[name] == nil then
        groups[name] = readGroup(nil, customDefault(name))
        saveGroups()
        return name
      end
    end
  end

  -- Deletes a custom group with its abilities. Built-in groups stay.
  function s.deleteGroup(name)
    if groups[name] == nil or indexOf(savedgroups.CUSTOM_GROUPS, name) == nil then
      return
    end
    groups[name] = nil
    saveGroups()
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

  -- Adds key to the end of name's list for style, taking it out of every other list that shows with style.
  -- Returns false, changing nothing, when that list is full.
  function s.add(name, style, key)
    local list = listFor(name, style)
    if indexOf(list, key) == nil and #list >= savedgroups.MAX_GROUP_KEYS then
      return false
    end
    removeKey(key, style)
    table.insert(list, key)
    saveGroups()
    return true
  end

  -- Takes key out of every list that shows with style.
  function s.remove(key, style)
    removeKey(key, style)
    saveGroups()
  end

  -- Moves key to index within name's list for style.
  function s.move(key, name, style, index)
    local list = listFor(name, style)
    local from = indexOf(list, key)
    if from == nil then
      return
    end
    table.remove(list, from)
    table.insert(list, clamp(index, 1, #list + 1), key)
    saveGroups()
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
    saveGroups()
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
