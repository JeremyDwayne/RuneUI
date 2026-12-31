-- Saved profiles: named sets of settings in the order the player lists them, among the groups they are sorted into, the
-- one in use and the profile each character last used, all in the "profiles" key. store(id) maps the saved parts'
-- keys onto a profile's own, and profile 1, Default, keeps the bare keys. The oldest profile stands in for one that is
-- gone. A character is known by a hash of its display name, so no name is saved, and is new until it has a profile
-- here. Pure: the store has get(key), set(key, table) and, to drop a deleted profile's keys, delete(key).
local profilegroups = require("src/settings/profilegroups")
local profilestring = require("src/settings/profilestring")
local resetmodules = require("src/settings/resetmodules")
local savedcooldownbars = require("src/settings/savedcooldownbars")
local util = require("src/lib/util")

local profiles = {}

-- The keys each profile holds its own copy of, beside one for each cooldown bar: the appearance, how far the profile
-- was upgraded and each src/settings/resetmodules module's. Every other key, such as learned abilities, recent colours
-- and the buff family members seen, is shared by all profiles. Players keep exports as backups and import takes only
-- these keys, so a key src/settings/savedupgrade moves elsewhere stays among them.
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
-- All a profile holds, as src/settings/resetmodules' keysIn and copyKeys take a module.
local WHOLE = { keys = profiles.KEYS, bars = true }

-- Whether each profile holds its own copy of key: one of KEYS, or a cooldown bar's, such as "bar/major" or
-- "bar/custom7".
local function isOwn(key)
  if PER_PROFILE[key] then
    return true
  end
  local name = type(key) == "string"
    and key:sub(1, #savedcooldownbars.PREFIX) == savedcooldownbars.PREFIX
    and key:sub(#savedcooldownbars.PREFIX + 1)
  if not name then
    return false
  end
  for _, bar in ipairs(savedcooldownbars.BUILT_IN) do
    if bar.name == name then
      return true
    end
  end
  return savedcooldownbars.customNumber(name) ~= nil
end

-- What a profile's store holds, by key, as a src/settings/profilestring string carries it: as saved, so that a later
-- version loads it just as it would the profile itself. Only debuffs seen with no choice made and the bars as an
-- earlier version saved them stay behind.
local function toShare(from)
  local data = {}
  for _, key in ipairs(resetmodules.keysIn(WHOLE, from)) do
    data[key] = from.get(key)
  end
  if data[savedcooldownbars.INDEX] ~= nil then
    data.cooldownGroups = nil
  end
  for _, key in ipairs({ "trackedTarget", "trackedPlayer" }) do
    if type(data[key]) == "table" then
      local chosen = {}
      for sprite, choice in pairs(data[key]) do
        if choice ~= "seen" then
          chosen[sprite] = choice
        end
      end
      data[key] = chosen
    end
  end
  return data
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

-- The id of the oldest profile among list, the index's profiles and groups, or nil when it holds only groups.
local function oldest(list)
  local first = nil
  for _, e in ipairs(list) do
    if e.id ~= nil then
      first = math.min(first or e.id, e.id)
    end
  end
  return first
end

-- Reads the index in its saved order, dropping malformed entries and putting Default first when no profile is left. A
-- profile whose group is not over it brings that back.
local function readIndex(saved)
  saved = util.tableOr(saved)
  local list, known, taken = {}, {}, {}
  local nextId = 2
  for _, entry in ipairs(util.tableOr(saved.list)) do
    entry = util.tableOr(entry)
    local id, name, group = math.tointeger(entry.id), cleanName(entry.name), cleanName(entry.group)
    if entry.id == nil and name then
      profilegroups.add(list, name, entry.closed)
    elseif id and id >= profiles.DEFAULT and not known[id] and name and not taken[name:lower()] then
      local profile = { id = id, name = name }
      if group then
        profilegroups.put(list, profile, profilegroups.add(list, group).name)
      else
        list[#list + 1] = profile
      end
      known[id] = true
      taken[name:lower()] = true
      nextId = math.max(nextId, id + 1)
    end
  end
  if next(known) == nil then
    table.insert(list, 1, { id = profiles.DEFAULT, name = "Default" })
    known[profiles.DEFAULT] = true
  end
  local active, first = math.tointeger(saved.active), oldest(list)
  local characters = {}
  for key, id in pairs(util.tableOr(saved.characters)) do
    id = math.tointeger(id)
    if type(key) == "string" and id then
      characters[key] = known[id] and id or first
    end
  end
  return {
    list = list,
    known = known,
    active = known[active] and active or first,
    nextId = math.max(nextId, math.tointeger(saved.nextId) or 0),
    characters = characters,
    -- Whether characters holds every one seen, and not only those off Default as it once did.
    counted = saved.counted == true,
  }
end

-- Whether store holds a profile's setting, which a profile new to RuneUI does not.
function profiles.used(store)
  for _, key in ipairs(profiles.KEYS) do
    if store.get(key) ~= nil then
      return true
    end
  end
  return false
end

-- A store that keeps what it is given in memory, and its table of values by key.
function profiles.memory()
  local data = {}
  return {
    get = function(key)
      return data[key]
    end,
    set = function(key, value)
      data[key] = value
    end,
    delete = function(key)
      data[key] = nil
    end,
  },
    data
end

-- A store that passes each call on: to(key) returns the store that holds key and the key it has there.
local function routed(to)
  return {
    get = function(key)
      local store, at = to(key)
      return store.get(at)
    end,
    set = function(key, value)
      local store, at = to(key)
      store.set(at, value)
    end,
    delete = function(key)
      local store, at = to(key)
      store.delete(at)
    end,
  }
end

-- Loads the profiles from store. Returns { groups, free, list, entry, version, active, name, store, trial, add, copy,
-- untouched, keep, rename, heir, delete, use, countCharacters, setCharacter, isNew, markSeen, export, import }, groups
-- being src/settings/profilegroups over them.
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

  -- Every profile, without the groups.
  local function all()
    local list = {}
    for _, e in ipairs(index.list) do
      list[#list + 1] = e.id ~= nil and e or nil
    end
    return list
  end

  local function entry(id)
    for _, e in ipairs(all()) do
      if e.id == id then
        return e
      end
    end
  end

  local function taken(name, except)
    for _, e in ipairs(all()) do
      if e.id ~= except and e.name:lower() == name:lower() then
        return true
      end
    end
    return false
  end

  local p = { groups = profilegroups.create(index, cleanName, save) }

  -- name, or name and the first number from 2 that makes it free, cut to fit.
  function p.free(name)
    local n = 1
    local candidate = name
    while taken(candidate) do
      n = n + 1
      local suffix = " " .. n
      candidate = name:sub(1, profiles.NAME_MAX - #suffix) .. suffix
    end
    return candidate
  end

  -- Every profile as { id, name, group }, in the player's order, group being the name of the one it is in or nil, and
  -- the one with an id. Both are read-only.
  p.list, p.entry = all, entry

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
    local prefix = id == profiles.DEFAULT and "" or "p" .. id .. "/"
    return routed(function(key)
      return store, isOwn(key) and prefix .. key or key
    end)
  end

  -- A store like a profile's that keeps its own settings in memory, a copy of profile id's or empty with no id, and
  -- saves only what every profile shares. keep saves it.
  function p.trial(id)
    local own = profiles.memory()
    local trial = routed(function(key)
      return isOwn(key) and own or store, key
    end)
    if id ~= nil then
      resetmodules.copyKeys(WHOLE, p.store(id), trial)
    end
    return trial
  end

  -- Adds an empty profile, which loads as the defaults, named name, in the group called group or in none for nil.
  -- Returns its id.
  function p.add(name, group)
    local id = index.nextId
    index.nextId = id + 1
    profilegroups.put(index.list, { id = id, name = p.free(cleanName(name)) }, group)
    index.known[id] = true
    save()
    return id
  end

  -- Adds a profile holding a copy of profile id's settings, in the group that is in, named name or, for nil, after it.
  -- Returns its id.
  function p.copy(id, name)
    local from = entry(id)
    local copy = p.add(name or util.copyTitle(from.name, profiles.NAME_MAX), from.group)
    resetmodules.copyKeys(WHOLE, p.store(id), p.store(copy))
    return copy
  end

  -- Whether the only profile is the one a new install starts with, which no character has yet.
  function p.untouched()
    return index.counted and #index.list == 1 and next(index.characters) == nil
  end

  -- Saves the settings trial, a p.trial, holds as a profile named name: the one a new install starts with while that is
  -- untouched, else one added. Returns its id.
  function p.keep(trial, name)
    local id = index.active
    if p.untouched() then
      p.rename(id, name)
    else
      id = p.add(name)
    end
    resetmodules.copyKeys(WHOLE, trial, p.store(id))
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

  -- The id of the profile that takes over where id is in use once that is deleted, or nil when id is the only one.
  function p.heir(id)
    local others = {}
    for _, e in ipairs(all()) do
      others[#others + 1] = e.id ~= id and e or nil
    end
    return oldest(others)
  end

  -- Deletes profile id and its settings, and its heir takes over. The only profile cannot be deleted. Returns whether
  -- it was deleted.
  function p.delete(id)
    local e, heir = entry(id), p.heir(id)
    if e == nil or heir == nil then
      return false
    end
    local from = p.store(id)
    for _, key in ipairs(resetmodules.keysIn(WHOLE, from)) do
      from.delete(key)
    end
    table.remove(index.list, util.indexOf(index.list, e))
    index.known[id] = nil
    for key, used in pairs(index.characters) do
      if used == id then
        index.characters[key] = heir
      end
    end
    if index.active == id then
      index.active = heir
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

  -- Sets the character playing by its display name. Returns the id of the profile it last used, the oldest when
  -- it has none. The first on an install from before characters were counted is not new, as RuneUI was set up on one.
  function p.setCharacter(name)
    character = profiles.characterKey(name)
    if not index.counted then
      index.characters[character] = index.characters[character] or oldest(index.list)
      p.countCharacters()
    end
    return index.characters[character] or oldest(index.list)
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

  -- Profile id as a src/settings/profilestring string, or nil and "long" when it is longer than a text field holds.
  function p.export(id)
    local text = profilestring.write(p.name(id) or "Profile", toShare(p.store(id)))
    return text, text == nil and "long" or nil
  end

  -- Adds the profile a src/settings/profilestring string holds under the name it has there, keeping only the tables
  -- under KEYS and its bars'. Returns its id, or nil and src/settings/profilestring's reason.
  function p.import(text)
    local named, data = profilestring.read(text)
    if named == nil then
      return nil, data
    end
    local id = p.add(cleanName(named) or "Imported")
    local to = p.store(id)
    for key, value in pairs(data) do
      if type(value) == "table" and isOwn(key) then
        to.set(key, value)
      end
    end
    return id
  end

  return p
end

return profiles
