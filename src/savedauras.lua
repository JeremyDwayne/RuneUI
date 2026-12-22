-- Saved aura choices: the row each buff icon belongs to, which debuffs each debuff row tracks, the upkeep buffs and
-- src/families families kept up, the order of each kind of aura icon and the weapons each icon shows with, how each
-- row shows as src/timerbars, each buff's and combat style's bar colour, the custom buff groups, and the member of
-- each family last seen, which every profile shares. Pure: reads and
-- writes go through a store with get(key) and set(key, table), so specs use a fake.
local families = require("src/families")
local labels = require("src/labels")
local showrules = require("src/showrules")
local spirits = require("src/spirits")
local style = require("src/style")
local timerbars = require("src/timerbars")
local util = require("src/util")

local savedauras = {}

-- Aura rows a buff icon can be sorted into.
local AURA_CATEGORIES = { combat = true, upkeep = true, hidden = true, removed = true }
-- Saved keys of each debuff row's tracked choices, by kind.
local TRACKED_KEYS = { target = "trackedTarget", player = "trackedPlayer" }
-- Saved keys of each aura kind's icon order.
local ORDER_KEYS = { buffs = "orderBuffs", target = "orderTarget", player = "orderPlayer" }
-- The aura rows whose src/timerbars records the "auraTimers" key holds.
local TIMER_ROWS = { "combatBuffs", "upkeepBuffs", "playerDebuffs", "targetDebuffs" }
-- Custom buff groups: a title's length, an icon size's default and range, and each label's id on the Look tab's
-- table with its default src/labels setting, as the buff rows' are.
local GROUP_TITLE_MAX = 20
savedauras.GROUP_SIZE = { default = 30, min = 18, max = 56 }
savedauras.GROUP_LABELS = {
  Time = { on = true, place = 5, x = 0, y = 0, size = "hud", colour = "hud" },
  Stacks = { on = true, place = 3, x = 0, y = 0, size = "hud", colour = "hud" },
}
-- Counts every change to the custom groups and every load of them, so a version from another profile never matches.
local groupsVersion = 0

-- The number in a custom buff group's element name, such as 2 for "buffs2", or nil for any other name.
function savedauras.groupNumber(name)
  return type(name) == "string" and math.tointeger(tonumber(name:match("^buffs(%d+)$"))) or nil
end

-- What a custom buff group holds a debuff by: its kind, "player" for one on you or "target" for one you inflict, and
-- its icon, a sprite id or minus an item id, such as "target:14310".
function savedauras.debuffEntry(kind, sprite)
  return kind .. ":" .. sprite
end

-- The kind and icon a debuff's entry names, each worked out once, or nil for a buff's or an ability's.
local debuffs = {}
function savedauras.debuffOf(entry)
  local found = debuffs[entry]
  if found == nil then
    local kind, sprite = tostring(entry):match("^(%a+):(%-?%d+)$")
    found = TRACKED_KEYS[kind] ~= nil and { kind = kind, sprite = math.tointeger(tonumber(sprite)) } or false
    debuffs[entry] = found
  end
  if found and found.sprite then
    return found.kind, found.sprite
  end
end

-- An icon map, { [tostring(sprite)] = value }, keeping entries whose key is a whole number, a sprite id or minus an
-- item id, or with keys an ability key such as DEFENCE_RESONANCE, and whose value passes valid.
local function readMap(saved, valid, keys)
  local out = {}
  if type(saved) ~= "table" then
    return out
  end
  for sprite, value in pairs(saved) do
    local n = math.tointeger(tonumber(sprite))
    local key = n and tostring(n) or keys and type(sprite) == "string" and sprite:match("^%u[%u%d_]*$")
    if key and valid(value) then
      out[key] = value
    end
  end
  return out
end

local function isRgb(value)
  local rgb = math.tointeger(value)
  return type(value) == "number" and rgb ~= nil and rgb >= 0 and rgb <= 0xFFFFFF
end

-- The style colours saved, { [style] = rgb }, keeping only the styles src/style colours.
local function readStyleColours(saved)
  local out = {}
  for name in pairs(style.STYLE_COLOURS) do
    if type(saved) == "table" and isRgb(saved[name]) then
      out[name] = math.tointeger(saved[name])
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

-- The families a profile keeps up, { families }: the ids of families listed, each once.
local function readMissing(saved)
  saved = type(saved) == "table" and saved or {}
  local out = { families = {} }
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

-- value cut to GROUP_TITLE_MAX characters without surrounding spaces, or nil when that leaves nothing.
local function groupTitle(value)
  if type(value) ~= "string" then
    return nil
  end
  local cut = value:gsub("[%c<>]", ""):sub(1, GROUP_TITLE_MAX):match("^%s*(.-)%s*$")
  return cut ~= "" and cut or nil
end

-- A custom group's entries: whole numbers, ability keys such as "DEFENCE_RESONANCE" and debuffEntry strings, each
-- once.
local function readEntries(saved)
  local out = {}
  for _, entry in ipairs(type(saved) == "table" and saved or {}) do
    local key = type(entry) == "string" and (entry:match("^%u[%u%d_]*$") or savedauras.debuffOf(entry) and entry)
    local value = key or math.tointeger(entry)
    if value ~= nil and util.indexOf(out, value) == nil then
      out[#out + 1] = value
    end
  end
  return out
end

-- A custom group's record from saved: { name, title, sprites, size, labels, timers, on }, or nil when saved has no
-- number. sprites lists its buffs as sprite ids, minus item ids, or the cooldown keys of abilities whose buff it shows,
-- and its debuffs as debuffEntry strings, and on is whether it shows on the HUD.
local function readGroup(saved)
  local number = type(saved) == "table" and math.tointeger(saved.id)
  if not number or number < 1 then
    return nil
  end
  local sprites = readEntries(saved.sprites)
  local size = math.tointeger(saved.size)
  local limits = savedauras.GROUP_SIZE
  local own = type(saved.labels) == "table" and saved.labels or {}
  local record = {
    name = "buffs" .. number,
    title = groupTitle(saved.title) or ("Group " .. number),
    sprites = sprites,
    size = size and clamp(size, limits.min, limits.max) or limits.default,
    labels = {},
    timers = timerbars.read(saved.timers),
    on = saved.on ~= false,
  }
  for id, default in pairs(savedauras.GROUP_LABELS) do
    record.labels[id] = labels.read(own[id], default)
  end
  return record
end

-- The custom groups from saved, each once by number.
local function readGroups(saved)
  local out = {}
  local taken = {}
  for _, entry in ipairs(type(saved) == "table" and saved or {}) do
    local record = readGroup(entry)
    if record ~= nil and not taken[record.name] then
      taken[record.name] = true
      out[#out + 1] = record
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
  local colours = readMap(store.get("auraColours"), isRgb, true)
  local styleColours = readStyleColours(store.get("styleColours"))
  local missing = readMissing(store.get("missingBuffs"))
  local seen = readSeen(store.get("seenFamilies"))
  -- A Keep up saved on a family's member before Keep up kept up whole families keeps up its family, under that
  -- member until another shows, and is saved so at once.
  local moved = false
  for key in pairs(keepUp) do
    local sprite = math.tointeger(tonumber(key))
    local family = families.of(sprite)[1]
    if family ~= nil then
      keepUp[key] = nil
      moved = true
      seen[family] = seen[family] or sprite
      if util.indexOf(missing.families, family) == nil then
        missing.families[#missing.families + 1] = family
      end
    end
  end
  if moved then
    store.set("keepUp", keepUp)
    store.set("missingBuffs", { families = missing.families })
    store.set("seenFamilies", seen)
  end
  local timers = readTimers(store.get("auraTimers"))
  local groups = readGroups(store.get("buffGroups"))
  groupsVersion = groupsVersion + 1
  -- Whether a custom group reads the target, and the groups' version that was worked out for.
  local readsTarget, targetVersion = false, nil
  local anyWeapon = showrules.read(nil)
  -- Counts changes to aura rows, tracking and order, so callers rebuild what depends on them only after one.
  local auraVersion = 0

  local s = {}

  -- { [tostring(sprite)] = "combat" | "upkeep" | "hidden" | "removed" }: the aura row each buff icon seen so far
  -- joins, or removed for one taken off Hidden, which stays off the HUD and the Buffs page until tracked again.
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

  -- Files the one tracker for the necromancy spirits in the upkeep row, kept up while a necromancy weapon is worn.
  function s.trackArmy()
    s.setAuraCategory(spirits.ARMY, "upkeep")
    s.setKeepUp(spirits.ARMY, true)
    s.setAuraRule("buffs", spirits.ARMY, showrules.read({ styles = { necromancy = true } }))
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

  -- { [tostring(sprite)] = true } for each upkeep buff of no src/families family that keeps a tile while missing.
  function s.keepUp()
    return keepUp
  end

  -- Whether sprite keeps a tile while missing: its family, the first it belongs to, such as Overload for an elder
  -- overload salve, or for a buff of no family the buff itself.
  function s.keepsUp(sprite)
    local family = families.of(sprite)[1]
    if family ~= nil then
      return util.indexOf(missing.families, family) ~= nil
    end
    return keepUp[tostring(sprite)] == true
  end

  -- Keeps up sprite's family, or sprite itself for a buff of no family, or stops.
  function s.setKeepUp(sprite, on)
    local family = families.of(sprite)[1]
    if family == nil then
      keepUp[tostring(sprite)] = on or nil
      store.set("keepUp", keepUp)
      return
    end
    local list = {}
    for _, id in ipairs(missing.families) do
      if id ~= family then
        list[#list + 1] = id
      end
    end
    if on then
      list[#list + 1] = family
    end
    s.setMissingBuffs(list)
  end

  -- { families }: the src/families ids whose missing tiles the upkeep row shows once seen. Read only; holders keep
  -- it, as setMissingBuffs changes it in place.
  function s.missingBuffs()
    return missing
  end

  function s.setMissingBuffs(list)
    missing.families = readMissing({ families = list }).families
    store.set("missingBuffs", { families = missing.families })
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

  -- Bar colours shown while a colour drag previews them, by buff key and by style, until the next save.
  local previewColours, previewStyles = {}, {}

  -- The key the bar colour of a sprite, an ability key or a debuffEntry is saved under: a debuff's is its icon's, so a
  -- custom group shares it with the debuff's own row.
  local function colourKey(entry)
    local _, sprite = savedauras.debuffOf(entry)
    return tostring(sprite or entry)
  end

  -- The bar colour picked for the buff under sprite, 0xRRGGBB, or nil for none. Read only.
  function s.auraColour(sprite)
    local key = colourKey(sprite)
    return previewColours[key] or colours[key]
  end

  -- Saves the bar colour of the buff under sprite, nil for the row's, or with preview shows it until the next save
  -- without saving it, as a colour drag does before its release, a nil preview showing the saved one again. Returns
  -- whether it changed.
  function s.setAuraColour(sprite, rgb, preview)
    local key = colourKey(sprite)
    if rgb == nil and preview then
      if previewColours[key] == nil then
        return false
      end
      previewColours[key] = nil
      return true
    elseif rgb == nil then
      if colours[key] == nil and previewColours[key] == nil then
        return false
      end
      colours[key], previewColours[key] = nil, nil
      store.set("auraColours", colours)
      return true
    end
    if not isRgb(rgb) or s.auraColour(sprite) == rgb and (preview or previewColours[key] == nil) then
      return false
    end
    previewColours[key] = preview and rgb or nil
    if not preview then
      colours[key] = rgb
      store.set("auraColours", colours)
    end
    return true
  end

  -- The bar colour of a combat style, one of src/style's STYLE_COLOURS names: the one saved or the game's.
  function s.styleColour(name)
    return previewStyles[name] or styleColours[name] or style.STYLE_COLOURS[name]
  end

  -- Saves a combat style's bar colour, or with preview shows it until the next save. Returns whether it changed.
  function s.setStyleColour(name, rgb, preview)
    if style.STYLE_COLOURS[name] == nil or not isRgb(rgb) then
      return false
    end
    if s.styleColour(name) == rgb and (preview or previewStyles[name] == nil) then
      return false
    end
    previewStyles[name] = preview and rgb or nil
    if not preview then
      styleColours[name] = rgb
      store.set("styleColours", styleColours)
    end
    return true
  end

  -- Saves each row's src/timerbars record, keeping only what differs from the defaults.
  local function saveTimers()
    local out = {}
    for row, record in pairs(timers) do
      out[row] = timerbars.saving(record)
    end
    store.set("auraTimers", out)
  end

  local function groupOf(name)
    for i, group in ipairs(groups) do
      if group.name == name then
        return group, i
      end
    end
  end

  -- Saves the custom groups, each with only what differs from the defaults.
  local function saveGroups()
    groupsVersion = groupsVersion + 1
    local out = {}
    for i, group in ipairs(groups) do
      local entry = { id = savedauras.groupNumber(group.name), title = group.title, sprites = group.sprites }
      if group.size ~= savedauras.GROUP_SIZE.default then
        entry.size = group.size
      end
      entry.timers = timerbars.saving(group.timers)
      if not group.on then
        entry.on = false
      end
      entry.labels = labels.saving({ labels = group.labels }, savedauras.GROUP_LABELS).labels
      out[i] = entry
    end
    store.set("buffGroups", out)
  end

  -- The src/timerbars record of row, an aura row's or custom group's name, or nil for none. Read only.
  function s.auraTimers(row)
    local group = groupOf(row)
    return group and group.timers or timers[row]
  end

  -- The custom groups' element names, in the order made.
  function s.buffGroupNames()
    local names = {}
    for i, group in ipairs(groups) do
      names[i] = group.name
    end
    return names
  end

  -- Custom group name's { name, title, sprites, size, labels, timers, on }, or nil for none. Read only.
  function s.buffGroup(name)
    return (groupOf(name))
  end

  -- Whether a custom group that is on holds a debuff you inflict, which needs the target read.
  function s.buffGroupsReadTarget()
    if targetVersion ~= groupsVersion then
      targetVersion, readsTarget = groupsVersion, false
      for _, group in ipairs(groups) do
        for _, entry in ipairs(group.on and group.sprites or {}) do
          readsTarget = readsTarget or savedauras.debuffOf(entry) == "target"
        end
      end
    end
    return readsTarget
  end

  -- A number that changes with every change to the custom groups and every load of them.
  function s.buffGroupsVersion()
    return groupsVersion
  end

  -- Adds an empty custom group after the others, named Group and its number. Returns its name.
  function s.addBuffGroup()
    local number = 0
    for _, group in ipairs(groups) do
      number = math.max(number, savedauras.groupNumber(group.name))
    end
    local group = readGroup({ id = number + 1 })
    groups[#groups + 1] = group
    saveGroups()
    return group.name
  end

  -- Renames custom group name. Returns whether it took the title: an empty one is refused.
  function s.renameBuffGroup(name, title)
    local group = groupOf(name)
    title = groupTitle(title)
    if group == nil or title == nil then
      return false
    end
    if title ~= group.title then
      group.title = title
      saveGroups()
    end
    return true
  end

  -- Moves custom group name to index in the list. Returns whether it moved.
  function s.moveBuffGroup(name, index)
    local group, from = groupOf(name)
    index = from and math.max(1, math.min(#groups, index))
    if from == nil or index == from then
      return false
    end
    table.remove(groups, from)
    table.insert(groups, index, group)
    saveGroups()
    return true
  end

  -- Deletes custom group name with its buffs and settings. Returns whether it was deleted.
  function s.deleteBuffGroup(name)
    local _, at = groupOf(name)
    if at == nil then
      return false
    end
    table.remove(groups, at)
    saveGroups()
    return true
  end

  -- Puts sprite, a sprite id, minus an item id, an ability key or a debuffEntry, in custom group name, after its
  -- others, or takes it out. Returns whether that changed the group.
  function s.setInBuffGroup(name, sprite, on)
    local group = groupOf(name)
    local at = group and util.indexOf(group.sprites, sprite)
    if group == nil or (at ~= nil) == on then
      return false
    end
    if on then
      group.sprites[#group.sprites + 1] = sprite
    else
      table.remove(group.sprites, at)
    end
    saveGroups()
    return true
  end

  -- Sets the order of custom group name's buffs, list holding each of them once.
  function s.setBuffGroupOrder(name, list)
    local group = groupOf(name)
    if group ~= nil then
      group.sprites = readEntries(list)
      saveGroups()
    end
  end

  -- Turns custom group name on or off the HUD, saving only a change.
  function s.setBuffGroupOn(name, on)
    local group = groupOf(name)
    if group ~= nil and group.on ~= on then
      group.on = on
      saveGroups()
    end
  end

  -- Saves custom group name's icon size, clamped to GROUP_SIZE.
  function s.setBuffGroupSize(name, size)
    local group = groupOf(name)
    local limits = savedauras.GROUP_SIZE
    size = math.tointeger(size)
    if group ~= nil and size ~= nil and clamp(size, limits.min, limits.max) ~= group.size then
      group.size = clamp(size, limits.min, limits.max)
      saveGroups()
    end
  end

  -- Saves field of custom group name's label id, "Time" or "Stacks", as src/labels checks it, or with preview shows it
  -- until the next save without saving it. Returns whether it changed, or saved a previewed value.
  local labelPreviewed = false
  function s.setBuffGroupLabel(name, id, field, value, preview)
    local group = groupOf(name)
    local setting = group and group.labels[id]
    value = labels.check(field, value)
    if setting == nil or value == nil or value == setting[field] and (preview or not labelPreviewed) then
      return false
    end
    setting[field] = value
    labelPreviewed = preview == true
    if preview then
      groupsVersion = groupsVersion + 1
    else
      saveGroups()
    end
    return true
  end

  -- Puts custom group name's labels back to their defaults.
  function s.resetBuffGroupLabels(name)
    local group = groupOf(name)
    if group ~= nil then
      for id, default in pairs(savedauras.GROUP_LABELS) do
        group.labels[id] = labels.read(nil, default)
      end
      saveGroups()
    end
  end

  -- Saves field of row's src/timerbars record as src/timerbars checks it, or with preview shows it until the next save
  -- without saving it, as a colour drag does before its release. Returns whether it changed, or saved a previewed
  -- value.
  local previewed = false
  function s.setAuraTimer(row, field, value, preview)
    local group = groupOf(row)
    local record = group and group.timers or timers[row]
    value = timerbars.check(field, value)
    if record == nil or value == nil or value == record[field] and (preview or not previewed) then
      return false
    end
    record[field] = value
    previewed = preview == true
    if group ~= nil then
      groupsVersion = groupsVersion + 1
      if not preview then
        saveGroups()
      end
    elseif not preview then
      saveTimers()
    end
    return true
  end

  return s
end

return savedauras
