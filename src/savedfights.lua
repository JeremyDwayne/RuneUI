-- Saved boss fights: each character's last fights from src/fights, one record per key with an index of their ids,
-- kept outside the profiles since they are records and not settings. A character is known by the key
-- src/profiles gives its name, so no name is saved. Pure: reads and writes go through a store with get(key),
-- set(key, table) and delete(key), so specs use a fake.
local util = require("src/util")

local savedfights = {}

local whole = util.whole

-- The most fights kept for a character.
savedfights.MAX = 50
-- The record format written.
local VERSION = 1
-- The longest boss name and packed cast log read, and the most abilities.
local NAME_MAX = 60
local CASTS_MAX = 8000
local ABILITIES_MAX = 100

-- RuneDay 0 is 27 February 2002, this many days after 1 January 1970.
local RUNEDAY_EPOCH = 11745
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

-- A RuneDay, the game's count of days in UTC, as its day and month, such as "18 Dec". nil for no day.
function savedfights.dateText(runeday)
  if type(runeday) ~= "number" then
    return nil
  end
  local z = runeday + RUNEDAY_EPOCH + 719468
  local era = z // 146097
  local dayOfEra = z - era * 146097
  local yearOfEra = (dayOfEra - dayOfEra // 1460 + dayOfEra // 36524 - dayOfEra // 146096) // 365
  local dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra // 4 - yearOfEra // 100)
  local shifted = (5 * dayOfYear + 2) // 153
  local day = dayOfYear - (153 * shifted + 2) // 5 + 1
  local month = shifted < 10 and shifted + 3 or shifted - 9
  return string.format("%d %s", day, MONTHS[month])
end

-- A saved fight's cast log as src/fights gives it: a list of { ticks since the fight started, ability key }.
function savedfights.log(fight)
  local log = {}
  for ticks, index in fight.casts:gmatch("(%d+)%.(%d+)") do
    local ability = fight.abilities[tonumber(index)]
    if ability ~= nil then
      log[#log + 1] = { tonumber(ticks), ability.key }
    end
  end
  return log
end

local function isCount(value)
  return type(value) == "number" and value >= 0 and math.tointeger(value) ~= nil
end

-- A stored record as a fight, or nil when any part of it does not read.
local function read(id, record)
  if type(record) ~= "table" or record.v ~= VERSION then
    return nil
  end
  local boss, time, casts = record.boss, record.time, record.casts
  if type(boss) ~= "string" or boss == "" or #boss > NAME_MAX then
    return nil
  end
  if not isCount(record.ticks) or record.ticks < 1 or not isCount(record.damage) then
    return nil
  end
  if record.day ~= nil and not isCount(record.day) then
    return nil
  end
  if time ~= nil and (type(time) ~= "string" or not time:match("^%d%d?:%d%d$")) then
    return nil
  end
  if type(casts) ~= "string" or #casts > CASTS_MAX or type(record.abilities) ~= "table" then
    return nil
  end
  local abilities = {}
  for i, ability in ipairs(record.abilities) do
    if i > ABILITIES_MAX or type(ability) ~= "table" or type(ability.key) ~= "string" then
      return nil
    end
    abilities[i] = {
      key = ability.key,
      name = type(ability.name) == "string" and ability.name or nil,
      icon = type(ability.icon) == "number" and whole(ability.icon) or nil,
    }
  end
  return {
    id = id,
    boss = boss,
    day = record.day and whole(record.day),
    time = time,
    ticks = whole(record.ticks),
    damage = whole(record.damage),
    abilities = abilities,
    casts = casts,
  }
end

-- A finished src/fights fight as a record: its abilities in the order first cast, and its casts packed as
-- "ticks.ability" pairs, the ability by its place in that list.
local function record(fight, day, time)
  local abilities = {}
  local places = {}
  local casts = {}
  for i, cast in ipairs(fight.casts) do
    local key = cast[2]
    if places[key] == nil then
      local ability = fight.abilities[key] or {}
      abilities[#abilities + 1] = { key = key, name = ability.name, icon = ability.icon }
      places[key] = #abilities
    end
    casts[i] = cast[1] .. "." .. places[key]
  end
  return {
    v = VERSION,
    boss = fight.name,
    day = day,
    time = time,
    ticks = fight.ticks,
    damage = fight.damage,
    abilities = abilities,
    casts = table.concat(casts, ","),
  }
end

-- Loads character's fights from store, dropping any that does not read. character is a src/profiles character
-- key, or nil before the character is known, when nothing is listed or saved. Returns { list, add, delete, clear }:
-- list() gives the fights newest first, each { id, boss, day, time, ticks, damage, abilities, casts } with
-- abilities a list of { key, name, icon } and casts the packed log savedfights.log reads; add(fight, day, time)
-- saves a finished src/fights fight with the RuneDay and clock text it ended on, either nil when unread, drops
-- the oldest past MAX and returns the fight as listed, or nil for one that would not read back; delete(id) and
-- clear() remove one fight or all of them.
function savedfights.load(store, character)
  local indexKey = character and "fights." .. character
  local ids = {}
  local nextId = 1
  local list = {}

  local function key(id)
    return "fight." .. character .. "." .. id
  end

  local saved = character and store.get(indexKey)
  if type(saved) == "table" and type(saved.ids) == "table" then
    for _, value in ipairs(saved.ids) do
      local id = type(value) == "number" and whole(value)
      local fight = id and read(id, store.get(key(id)))
      if fight ~= nil then
        ids[#ids + 1] = id
        table.insert(list, 1, fight)
        nextId = math.max(nextId, id + 1)
      end
    end
    nextId = math.max(nextId, type(saved.next) == "number" and whole(saved.next) or 1)
  end

  local function saveIndex()
    if #ids == 0 then
      store.delete(indexKey)
    else
      store.set(indexKey, { v = VERSION, next = nextId, ids = ids })
    end
  end

  local s = {}

  function s.list()
    return list
  end

  function s.add(fight, day, time)
    if character == nil then
      return nil
    end
    local id = nextId
    local stored = record(fight, day, time)
    local added = read(id, stored)
    if added == nil then
      return nil
    end
    nextId = nextId + 1
    store.set(key(id), stored)
    ids[#ids + 1] = id
    table.insert(list, 1, added)
    while #ids > savedfights.MAX do
      store.delete(key(table.remove(ids, 1)))
      list[#list] = nil
    end
    saveIndex()
    return list[1]
  end

  function s.delete(id)
    local at = util.indexOf(ids, id)
    if at == nil then
      return
    end
    table.remove(ids, at)
    table.remove(list, #list - at + 1)
    store.delete(key(id))
    saveIndex()
  end

  function s.clear()
    for _, id in ipairs(ids) do
      store.delete(key(id))
    end
    ids = {}
    list = {}
    if character ~= nil then
      saveIndex()
    end
  end

  return s
end

return savedfights
