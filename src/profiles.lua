-- Saved profiles: named sets of settings, the one in use, and the profile each character last used, kept in one
-- "profiles" key of the store. Each profile's settings sit under keys of its own, which store(id) maps the saved
-- parts' keys onto, so src/settings loads every part from the profile in use. Default is profile 1, which keeps
-- the bare keys and cannot be deleted, though it can be renamed. A character is known by a hash of its display
-- name, so no name is saved. Pure: the store has get(key), set(key, table) and, to drop a deleted profile's keys,
-- delete(key).
local bardefs = require("src/bardefs")
local profilestring = require("src/profilestring")
local savedappearance = require("src/savedappearance")
local savedgroups = require("src/savedgroups")

local profiles = {}

-- The keys each profile holds its own copy of, beside one for each cooldown bar. Every other key, such as learned
-- abilities, recent colours and the buff family members seen, is shared by all profiles.
profiles.KEYS = {
  "layout",
  "anchors",
  "editMode",
  "cooldownGroups",
  savedgroups.INDEX,
  "appearance",
  "markers",
  "resourceBars",
  "stackGroup",
  "stackPlaces",
  "auras",
  "trackedTarget",
  "trackedPlayer",
  "keepUp",
  "missingBuffs",
  "auraRules",
  "auraTimers",
  "auraColours",
  "styleColours",
  "buffGroups",
  "orderBuffs",
  "orderTarget",
  "orderPlayer",
  "party",
  "windows",
  "hiddenNpcs",
  "ammo",
  "upgraded",
}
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

-- name trimmed and cut to NAME_MAX, without control characters or the < and > the game reads as markup, or nil
-- when nothing is left.
local function cleanName(name)
  if type(name) ~= "string" then
    return nil
  end
  name = name:gsub("[%c<>]", ""):match("^%s*(.-)%s*$"):sub(1, profiles.NAME_MAX)
  name = name:match("^(.-)%s*$")
  return name ~= "" and name or nil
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

-- Reads the index, keeping Default first under the name it was given and dropping malformed entries.
local function readIndex(saved)
  saved = type(saved) == "table" and saved or {}
  local entries = type(saved.list) == "table" and saved.list or {}
  local first = type(entries[1]) == "table"
    and math.tointeger(entries[1].id) == profiles.DEFAULT
    and cleanName(entries[1].name)
  local list = { { id = profiles.DEFAULT, name = first or "Default" } }
  local known = { [profiles.DEFAULT] = true }
  local taken = { [list[1].name:lower()] = true }
  local nextId = 2
  for _, entry in ipairs(entries) do
    local id = type(entry) == "table" and math.tointeger(entry.id)
    local name = type(entry) == "table" and cleanName(entry.name)
    if id and id > profiles.DEFAULT and not known[id] and name and not taken[name:lower()] then
      list[#list + 1] = { id = id, name = name }
      known[id] = true
      taken[name:lower()] = true
      nextId = math.max(nextId, id + 1)
    end
  end
  local active = math.tointeger(saved.active)
  local characters = {}
  for key, id in pairs(type(saved.characters) == "table" and saved.characters or {}) do
    id = math.tointeger(id)
    if type(key) == "string" and known[id] then
      characters[key] = id
    end
  end
  return {
    list = list,
    known = known,
    active = known[active] and active or profiles.DEFAULT,
    nextId = math.max(nextId, math.tointeger(saved.nextId) or 0),
    characters = characters,
  }
end

-- Loads the profiles from store. Returns { list, version, active, name, store, add, copy, rename, clear, delete,
-- use, setCharacter, export, import }.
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

  -- Every profile as { id, name }, Default first. Read-only.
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
    local from, to = p.store(id), p.store(copy)
    for _, key in ipairs(keysIn(from)) do
      local value = from.get(key)
      if value ~= nil then
        to.set(key, value)
      end
    end
    return copy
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

  -- Deletes every setting of profile id, which then loads as the defaults. The shared keys stay.
  function p.clear(id)
    local from = p.store(id)
    for _, key in ipairs(keysIn(from)) do
      from.delete(key)
    end
  end

  -- Deletes profile id and its settings, and Default takes over where it was in use. Default cannot be deleted.
  -- Returns whether it was deleted.
  function p.delete(id)
    local e, at = entry(id)
    if e == nil or id == profiles.DEFAULT then
      return false
    end
    p.clear(id)
    table.remove(index.list, at)
    index.known[id] = nil
    for key, used in pairs(index.characters) do
      if used == id then
        index.characters[key] = nil
      end
    end
    if index.active == id then
      index.active = profiles.DEFAULT
    end
    save()
    return true
  end

  -- Puts profile id in use, and remembers it for the character playing, once one is known.
  function p.use(id)
    if not index.known[id] then
      return
    end
    local changed = index.active ~= id
    index.active = id
    if character ~= nil then
      local kept = id ~= profiles.DEFAULT and id or nil
      changed = changed or index.characters[character] ~= kept
      index.characters[character] = kept
    end
    if changed then
      save()
    end
  end

  -- Sets the character playing by its display name. Returns the id of the profile it last used, Default when
  -- it has none.
  function p.setCharacter(name)
    character = profiles.characterKey(name)
    return index.characters[character] or profiles.DEFAULT
  end

  -- Profile id as a src/profilestring string, leaving out debuffs only seen with no choice made, the bars as an
  -- earlier version saved them and the look and resource bar fields at their defaults, or nil and "long" when it is
  -- longer than a text field holds.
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

  -- Adds the profile a src/profilestring string holds, keeping only the tables under KEYS and its bars', named
  -- name or, when name is empty, the name in the string. Returns its id, or nil and src/profilestring's reason.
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
