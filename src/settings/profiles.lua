-- Saved profiles: named sets of settings, the one in use, and the profile each character last used, all in the
-- "profiles" key, in the order the player lists them. store(id) maps the saved parts' keys onto a profile's own, and
-- profile 1, Default, keeps the bare keys and cannot be deleted. A character is known by a hash of its display name, so
-- no name is saved, and is new until it has a profile here. Pure: the store has get(key), set(key, table) and, to drop
-- a deleted profile's keys, delete(key).
local bardefs = require("src/settings/bardefs")
local profilestring = require("src/settings/profilestring")
local resetmodules = require("src/settings/resetmodules")
local savedappearance = require("src/settings/savedappearance")
local savedgroups = require("src/settings/savedgroups")
local util = require("src/lib/util")

local profiles = {}

-- The keys each profile holds its own copy of, beside one for each cooldown bar: the appearance, how far the profile
-- was upgraded and each src/settings/resetmodules module's. Every other key, such as learned abilities, recent colours
-- and the buff family members seen, is shared by all profiles.
profiles.KEYS = { "appearance", "upgraded" }
for _, module in ipairs(resetmodules.LIST) do
  for _, key in ipairs(module.keys or {}) do
    profiles.KEYS[#profiles.KEYS + 1] = key
  end
end
local PER_PROFILE = {}
for _, key in ipairs(profiles.KEYS) do
  PER_PROFILE[key] = true
end

-- Whether key is a cooldown bar's, such as "bar/major" or "bar/custom7".
local function isBar(key)
  local name = type(key) == "string"
    and key:sub(1, #savedgroups.PREFIX) == savedgroups.PREFIX
    and key:sub(#savedgroups.PREFIX + 1)
  if not name then
    return false
  end
  for _, group in ipairs(savedgroups.GROUPS) do
    if group.name == name then
      return true
    end
  end
  return savedgroups.customNumber(name) ~= nil
end

-- Whether a and b hold the same values, comparing tables by their contents.
local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end
  for k, v in pairs(a) do
    if not same(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end

-- A copy of saved, a stored table, without the fields equal to defaults'. Those listed in keep stay, as do labels,
-- which save only what differs already.
local function differences(saved, defaults, keep)
  local out = {}
  for field, value in pairs(saved) do
    if field == "labels" or keep[field] or not same(value, defaults[field]) then
      out[field] = value
    end
  end
  return out
end

-- An appearance saved without restyleWindows reads it as on, so it always goes with the rest.
local KEEP_LOOK = { restyleWindows = true }
local KEEP_NONE = {}

-- Every key a profile's store holds settings under: KEYS, then its bars'.
local function keysIn(store)
  local keys = { table.unpack(profiles.KEYS) }
  for _, name in ipairs(savedgroups.saved(store)) do
    keys[#keys + 1] = savedgroups.PREFIX .. name
  end
  return keys
end

profiles.DEFAULT = 1
profiles.NAME_MAX = 24
local INDEX = "profiles"

local function cleanName(name)
  return util.title(name, profiles.NAME_MAX)
end

-- The key a character's display name is kept under: an FNV-1a hash of the name as the game compares names,
-- ignoring case and reading underscores and non-breaking spaces as spaces.
function profiles.characterKey(name)
  name = name:lower():gsub("\194\160", " "):gsub("_", " ")
  local hash = 2166136261
  for i = 1, #name do
    hash = ((hash ~ name:byte(i)) * 16777619) & 0xffffffff
  end
  return string.format("c%08x", hash)
end

-- Reads the index in its saved order, dropping malformed entries and putting Default first when it is not among them.
local function readIndex(saved)
  saved = util.tableOr(saved)
  local list, known, taken = {}, {}, {}
  local nextId = 2
  for _, entry in ipairs(util.tableOr(saved.list)) do
    entry = util.tableOr(entry)
    local id, name = math.tointeger(entry.id), cleanName(entry.name)
    if id and id >= profiles.DEFAULT and not known[id] and name and not taken[name:lower()] then
      list[#list + 1] = { id = id, name = name }
      known[id] = true
      taken[name:lower()] = true
      nextId = math.max(nextId, id + 1)
    end
  end
  if not known[profiles.DEFAULT] then
    table.insert(list, 1, { id = profiles.DEFAULT, name = "Default" })
    known[profiles.DEFAULT] = true
  end
  local active = math.tointeger(saved.active)
  local characters = {}
  for key, id in pairs(util.tableOr(saved.characters)) do
    id = math.tointeger(id)
    if type(key) == "string" and id then
      characters[key] = known[id] and id or profiles.DEFAULT
    end
  end
  return {
    list = list,
    known = known,
    active = known[active] and active or profiles.DEFAULT,
    nextId = math.max(nextId, math.tointeger(saved.nextId) or 0),
    characters = characters,
    -- Whether characters holds every one seen, and not only those off Default as it once did.
    counted = saved.counted == true,
  }
end

-- Makes the profile settings store to holds the same as from's.
local function copyKeys(from, to)
  for _, key in ipairs(keysIn(to)) do
    to.delete(key)
  end
  for _, key in ipairs(keysIn(from)) do
    local value = from.get(key)
    if value ~= nil then
      to.set(key, value)
    end
  end
end

-- Loads the profiles from store. Returns { list, version, active, name, store, trial, add, copy, untouched, keep,
-- rename, move, delete, use, countCharacters, setCharacter, isNew, markSeen, export, import }.
function profiles.load(store)
  local index = readIndex(store.get(INDEX))
  local character = nil
  local version = 0

  local function save()
    version = version + 1
    store.set(INDEX, {
      list = index.list,
      active = index.active,
      nextId = index.nextId,
      characters = index.characters,
      counted = index.counted,
    })
  end

  local function prefix(id)
    return id == profiles.DEFAULT and "" or ("p" .. id .. "/")
  end

  local function entry(id)
    for i, e in ipairs(index.list) do
      if e.id == id then
        return e, i
      end
    end
  end

  local function taken(name, except)
    for _, e in ipairs(index.list) do
      if e.id ~= except and e.name:lower() == name:lower() then
        return true
      end
    end
    return false
  end

  -- name, or name and the first number from 2 that makes it free, cut to fit.
  local function unique(name)
    local n = 1
    local candidate = name
    while taken(candidate) do
      n = n + 1
      local suffix = " " .. n
      candidate = name:sub(1, profiles.NAME_MAX - #suffix) .. suffix
    end
    return candidate
  end

  local p = {}

  -- Every profile as { id, name }, in the player's order. Read-only.
  function p.list()
    return index.list
  end

  -- A number that changes with every change to the list, the profile in use or a character's profile.
  function p.version()
    return version
  end

  -- The id of the profile in use.
  function p.active()
    return index.active
  end

  -- Profile id's name, or nil.
  function p.name(id)
    local e = entry(id)
    return e and e.name
  end

  -- A store of profile id's settings: its own keys for those in KEYS, the shared ones for the rest.
  function p.store(id)
    local at = prefix(id)
    local function keyOf(key)
      return (PER_PROFILE[key] or isBar(key)) and at .. key or key
    end
    return {
      get = function(key)
        return store.get(keyOf(key))
      end,
      set = function(key, value)
        store.set(keyOf(key), value)
      end,
      delete = function(key)
        store.delete(keyOf(key))
      end,
    }
  end

  -- A store like a profile's that keeps its own settings in memory, a copy of profile id's or empty with no id, and
  -- saves only what every profile shares. keep saves it.
  function p.trial(id)
    local data = {}
    local function at(key)
      return (PER_PROFILE[key] or isBar(key)) and data or nil
    end
    local trial = {
      get = function(key)
        local own = at(key)
        if own == nil then
          return store.get(key)
        end
        return own[key]
      end,
      set = function(key, value)
        local own = at(key)
        if own == nil then
          store.set(key, value)
        else
          own[key] = value
        end
      end,
      delete = function(key)
        local own = at(key)
        if own == nil then
          store.delete(key)
        else
          own[key] = nil
        end
      end,
    }
    if id ~= nil then
      copyKeys(p.store(id), trial)
    end
    return trial
  end

  -- Adds an empty profile, which loads as the defaults, named name or the next free Profile n. Returns its id.
  function p.add(name)
    name = cleanName(name)
    if name == nil then
      local n = #index.list + 1
      while taken("Profile " .. n) do
        n = n + 1
      end
      name = "Profile " .. n
    end
    local id = index.nextId
    index.nextId = id + 1
    index.list[#index.list + 1] = { id = id, name = unique(name) }
    index.known[id] = true
    save()
    return id
  end

  -- Adds a profile named the next free Profile n holding a copy of profile id's settings. Returns its id.
  function p.copy(id)
    local copy = p.add()
    copyKeys(p.store(id), p.store(copy))
    return copy
  end

  -- Whether the only profile is the one a new install starts with, which no character has yet.
  function p.untouched()
    return index.counted and #index.list == 1 and next(index.characters) == nil
  end

  -- Saves the settings trial, a p.trial, holds as a profile named name: the one a new install starts with while that is
  -- untouched, else one added. Returns its id.
  function p.keep(trial, name)
    local id = profiles.DEFAULT
    if p.untouched() then
      p.rename(id, name)
    else
      id = p.add(name)
    end
    copyKeys(trial, p.store(id))
    return id
  end

  -- Renames profile id. Returns whether it took the name: an empty one or one another profile has is refused.
  function p.rename(id, name)
    local e = entry(id)
    name = cleanName(name)
    if e == nil or name == nil or taken(name, id) then
      return false
    end
    if e.name ~= name then
      e.name = name
      save()
    end
    return true
  end

  -- Moves profile id to place to in the list, from 1. Returns whether it moved.
  function p.move(id, to)
    local e, from = entry(id)
    if e == nil or to == from then
      return false
    end
    table.remove(index.list, from)
    table.insert(index.list, to, e)
    save()
    return true
  end

  -- Deletes profile id and its settings, and Default takes over where it was in use. Default cannot be deleted.
  -- Returns whether it was deleted.
  function p.delete(id)
    local e, at = entry(id)
    if e == nil or id == profiles.DEFAULT then
      return false
    end
    local from = p.store(id)
    for _, key in ipairs(keysIn(from)) do
      from.delete(key)
    end
    table.remove(index.list, at)
    index.known[id] = nil
    for key, used in pairs(index.characters) do
      if used == id then
        index.characters[key] = profiles.DEFAULT
      end
    end
    if index.active == id then
      index.active = profiles.DEFAULT
    end
    save()
    return true
  end

  -- Puts profile id in use, and remembers it for the character playing, once one is known, unless it stays new.
  function p.use(id, staysNew)
    if not index.known[id] then
      return
    end
    local changed = index.active ~= id
    index.active = id
    if character ~= nil and not staysNew then
      changed = changed or index.characters[character] ~= id
      index.characters[character] = id
    end
    if changed then
      save()
    end
  end

  -- Has every character without a profile here count as new, as on a new install.
  function p.countCharacters()
    index.counted = true
    save()
  end

  -- Sets the character playing by its display name. Returns the id of the profile it last used, Default when
  -- it has none. The first on an install from before characters were counted is not new, as RuneUI was set up on one.
  function p.setCharacter(name)
    character = profiles.characterKey(name)
    if not index.counted then
      index.characters[character] = index.characters[character] or profiles.DEFAULT
      p.countCharacters()
    end
    return index.characters[character] or profiles.DEFAULT
  end

  -- Whether the character playing is known and has no profile yet.
  function p.isNew()
    return character ~= nil and index.characters[character] == nil
  end

  -- Gives a new character the profile in use.
  function p.markSeen()
    if p.isNew() then
      p.use(index.active)
    end
  end

  -- Profile id as a src/settings/profilestring string, leaving out debuffs only seen with no choice made, the bars as
  -- an earlier version saved them and the look and resource bar fields at their defaults, or nil and "long" when it
  -- is longer than a text field holds.
  function p.export(id)
    local data = {}
    local from = p.store(id)
    for _, key in ipairs(keysIn(from)) do
      data[key] = from.get(key)
    end
    if data[savedgroups.INDEX] ~= nil then
      data.cooldownGroups = nil
    end
    if type(data.appearance) == "table" then
      data.appearance = differences(data.appearance, savedappearance.defaults(), KEEP_LOOK)
    end
    if type(data.resourceBars) == "table" then
      local bars = {}
      for name, bar in pairs(data.resourceBars) do
        local known = type(bar) == "table" and bardefs.BY_NAME[name] ~= nil
        bars[name] = known and differences(bar, bardefs.defaults(name), KEEP_NONE) or bar
      end
      data.resourceBars = bars
    end
    for _, key in ipairs({ "trackedTarget", "trackedPlayer" }) do
      local tracked = data[key]
      if type(tracked) == "table" then
        local chosen = {}
        for sprite, choice in pairs(tracked) do
          if choice ~= "seen" then
            chosen[sprite] = choice
          end
        end
        data[key] = chosen
      end
    end
    local text = profilestring.write(p.name(id) or "Profile", data)
    if #text > profilestring.MAX then
      return nil, "long"
    end
    return text
  end

  -- Adds the profile a src/settings/profilestring string holds, keeping only the tables under KEYS and its bars',
  -- named name or, when name is empty, the name in the string. Returns its id, or nil and
  -- src/settings/profilestring's reason.
  function p.import(text, name)
    local named, data = profilestring.read(text)
    if named == nil then
      return nil, data
    end
    local id = p.add(cleanName(name) or cleanName(named) or "Imported")
    local to = p.store(id)
    for key, value in pairs(data) do
      if type(value) == "table" and (PER_PROFILE[key] or isBar(key)) then
        to.set(key, value)
      end
    end
    return id
  end

  return p
end

return profiles
