-- Saved aura choices: the row each buff icon belongs to, which debuffs each debuff row tracks, the upkeep buffs and
-- src/families families kept up, the order of each kind of aura icon and the weapons each icon shows with, how each
-- row shows as src/timerbars, and the member of each family last seen, which every profile shares. Pure: reads and
-- writes go through a store with get(key) and set(key, table), so specs use a fake.
local families = require("src/families")
local showrules = require("src/showrules")
local timerbars = require("src/timerbars")

local savedauras = {}

-- Aura rows a buff icon can be sorted into.
local AURA_CATEGORIES = { combat = true, upkeep = true, hidden = true }
-- Saved keys of each debuff row's tracked choices, by kind.
local TRACKED_KEYS = { target = "trackedTarget", player = "trackedPlayer" }
-- Saved keys of each aura kind's icon order.
local ORDER_KEYS = { buffs = "orderBuffs", target = "orderTarget", player = "orderPlayer" }
-- The aura rows whose src/timerbars records the "auraTimers" key holds.
local TIMER_ROWS = { "combatBuffs", "upkeepBuffs", "playerDebuffs", "targetDebuffs" }

-- An icon map, { [tostring(sprite)] = value }, keeping entries whose key is a whole number, a sprite id or minus an
-- item id, and whose value passes valid.
local function readMap(saved, valid)
  local out = {}
  if type(saved) ~= "table" then
    return out
  end
  for sprite, value in pairs(saved) do
    local n = math.tointeger(tonumber(sprite))
    if n ~= nil and valid(value) then
      out[tostring(n)] = value
    end
  end
  return out
end

local function isChoice(value)
  return type(value) == "boolean" or value == "seen"
end

local function isTrue(value)
  return value == true
end

local function isCategory(value)
  return AURA_CATEGORIES[value] ~= nil
end

-- An icon order: a list of whole numbers, each once.
local function readOrder(saved)
  local out = {}
  local seen = {}
  if type(saved) ~= "table" then
    return out
  end
  for _, sprite in ipairs(saved) do
    local n = math.tointeger(sprite)
    if n ~= nil and not seen[n] then
      seen[n] = true
      out[#out + 1] = n
    end
  end
  return out
end

-- The rules of each kind's icons, { [kind] = { [tostring(sprite)] = rule } }, leaving out those that show with any
-- weapon.
local function readRules(saved)
  saved = type(saved) == "table" and saved or {}
  local out = {}
  for kind in pairs(ORDER_KEYS) do
    out[kind] = readMap(saved[kind], function(rule)
      return type(rule) == "table"
    end)
    for sprite, rule in pairs(out[kind]) do
      rule = showrules.with(showrules.read(rule), "show", "always")
      out[kind][sprite] = not showrules.anyWeapon(rule) and rule or nil
    end
  end
  return out
end

-- The families a profile keeps up, { families, always }: the ids of families listed, each once, and whether their
-- missing tiles show with no target.
local function readMissing(saved)
  saved = type(saved) == "table" and saved or {}
  local out = { families = {}, always = saved.always == true }
  local listed = {}
  for _, familyID in ipairs(type(saved.families) == "table" and saved.families or {}) do
    if families.BY_ID[familyID] ~= nil and not listed[familyID] then
      listed[familyID] = true
      out.families[#out.families + 1] = familyID
    end
  end
  return out
end

-- The member of each family seen, { [family] = member }, keeping only members of their family.
local function readSeen(saved)
  local out = {}
  for familyID, member in pairs(type(saved) == "table" and saved or {}) do
    for _, of in ipairs(families.of(math.tointeger(member))) do
      if of == familyID then
        out[familyID] = math.tointeger(member)
      end
    end
  end
  return out
end

-- Each row's src/timerbars record from saved.
local function readTimers(saved)
  saved = type(saved) == "table" and saved or {}
  local out = {}
  for _, row in ipairs(TIMER_ROWS) do
    out[row] = timerbars.read(saved[row])
  end
  return out
end

-- Loads the aura choices from store, dropping malformed entries.
function savedauras.load(store)
  local auras = readMap(store.get("auras"), isCategory)
  local tracked = {}
  for kind, key in pairs(TRACKED_KEYS) do
    tracked[kind] = readMap(store.get(key), isChoice)
  end
  local keepUp = readMap(store.get("keepUp"), isTrue)
  local orders = {}
  for kind, key in pairs(ORDER_KEYS) do
    orders[kind] = readOrder(store.get(key))
  end
  local rules = readRules(store.get("auraRules"))
  local missing = readMissing(store.get("missingBuffs"))
  local seen = readSeen(store.get("seenFamilies"))
  local timers = readTimers(store.get("auraTimers"))
  local anyWeapon = showrules.read(nil)
  -- Counts changes to aura rows, tracking and order, so callers rebuild what depends on them only after one.
  local auraVersion = 0

  local s = {}

  -- { [tostring(sprite)] = "combat" | "upkeep" | "hidden" }: the aura row each buff icon seen so far joins.
  function s.auras()
    return auras
  end

  -- Saves the category of a buff icon seen for the first time. No-op once the icon has one.
  function s.learnAura(sprite, category)
    if auras[tostring(sprite)] == nil then
      s.setAuraCategory(sprite, category)
    end
  end

  -- Moves a buff icon to another aura row.
  function s.setAuraCategory(sprite, category)
    auras[tostring(sprite)] = category
    auraVersion = auraVersion + 1
    store.set("auras", auras)
  end

  -- { [tostring(sprite)] = true | false | "seen" }: the debuffs of kind, "target" or "player", seen or chosen.
  function s.tracked(kind)
    return tracked[kind]
  end

  -- Lists a debuff of kind seen for the first time, with no choice. No-op once listed.
  function s.seeDebuff(kind, sprite)
    if tracked[kind][tostring(sprite)] == nil then
      s.setTracked(kind, sprite, "seen")
    end
  end

  function s.setTracked(kind, sprite, on)
    tracked[kind][tostring(sprite)] = on
    auraVersion = auraVersion + 1
    store.set(TRACKED_KEYS[kind], tracked[kind])
  end

  -- { buffs, target, player }: each kind's icons in the order sorted on the Buffs page.
  function s.orders()
    return orders
  end

  function s.setOrder(kind, list)
    orders[kind] = list
    auraVersion = auraVersion + 1
    store.set(ORDER_KEYS[kind], list)
  end

  -- A number that changes with every aura row, tracking or order change.
  function s.auraVersion()
    return auraVersion
  end

  -- { [tostring(sprite)] = true } for each upkeep buff that keeps a tile while missing.
  function s.keepUp()
    return keepUp
  end

  function s.setKeepUp(sprite, on)
    keepUp[tostring(sprite)] = on or nil
    store.set("keepUp", keepUp)
  end

  -- { families, always }: the src/families ids whose missing tiles the upkeep row shows once seen, and whether
  -- they show with no target. Read only; holders keep it, as setMissingBuffs changes it in place.
  function s.missingBuffs()
    return missing
  end

  function s.setMissingBuffs(list, always)
    local read = readMissing({ families = list, always = always })
    missing.families, missing.always = read.families, read.always
    store.set("missingBuffs", { families = missing.families, always = missing.always or nil })
  end

  -- { [family] = member }: the member of each src/families family that showed last, by family id. Read only.
  function s.seenFamilies()
    return seen
  end

  -- Records sprite, a buff icon that just appeared, as the member seen of each family it keeps up. A member that
  -- keeps up several, such as an elder overload salve, is taken only by those with none seen, so each family
  -- keeps the icon of its own. Saves only a change.
  function s.seeBuff(sprite)
    local of = families.of(sprite)
    local changed = false
    for _, familyID in ipairs(of) do
      if seen[familyID] ~= sprite and (#of == 1 or seen[familyID] == nil) then
        seen[familyID] = sprite
        changed = true
      end
    end
    if changed then
      store.set("seenFamilies", seen)
    end
  end

  -- The src/showrules rule of kind's icon for sprite, "buffs", "target" or "player", which names the weapons it shows
  -- with. Read only.
  function s.auraRule(kind, sprite)
    return rules[kind][tostring(sprite)] or anyWeapon
  end

  function s.setAuraRule(kind, sprite, rule)
    rules[kind][tostring(sprite)] = not showrules.anyWeapon(rule) and rule or nil
    store.set("auraRules", rules)
  end

  -- Saves each row's src/timerbars record, keeping only what differs from the defaults.
  local function saveTimers()
    local out = {}
    for row, record in pairs(timers) do
      out[row] = timerbars.saving(record)
    end
    store.set("auraTimers", out)
  end

  -- The src/timerbars record of row, an aura row's name, or nil for none. Read only.
  function s.auraTimers(row)
    return timers[row]
  end

  -- Saves field of row's src/timerbars record as src/timerbars checks it, or with preview shows it until the next save
  -- without saving it, as a colour drag does before its release. Returns whether it changed, or saved a previewed
  -- value.
  local previewed = false
  function s.setAuraTimer(row, field, value, preview)
    local record = timers[row]
    value = timerbars.check(field, value)
    if record == nil or value == nil or value == record[field] and (preview or not previewed) then
      return false
    end
    record[field] = value
    previewed = preview == true
    if not preview then
      saveTimers()
    end
    return true
  end

  return s
end

return savedauras
