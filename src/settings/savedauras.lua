-- Saved aura choices: which row, order and bars each buff and debuff icon shows with, what is tracked and kept up,
-- and the custom buff groups. Pure: reads and writes go through a store with get(key) and set(key, table), so specs
-- use a fake.
local aurarows = require("src/data/aurarows")
local edits = require("src/settings/edits")
local families = require("src/data/families")
local fields = require("src/settings/fields")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local showrules = require("src/track/showrules")
local spirits = require("src/data/spirits")
local style = require("src/settings/style")
local tileicon = require("src/settings/tileicon")
local tileicons = require("src/settings/tileicons")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedauras = {}

-- Aura rows a buff icon can be sorted into.
local AURA_CATEGORIES = { combat = true, upkeep = true, hidden = true, removed = true }
-- Saved keys of each debuff row's tracked choices, by kind.
local TRACKED_KEYS = { target = "trackedTarget", player = "trackedPlayer" }
-- The aura row of each kind of debuff.
local DEBUFF_ROWS = {}
for _, row in ipairs(aurarows) do
  if row.debuff then
    DEBUFF_ROWS[row.tracks] = row.name
  end
end
-- Saved keys of each aura kind's icon order.
local ORDER_KEYS = { buffs = "orderBuffs", target = "orderTarget", player = "orderPlayer" }
-- Custom buff groups: a title's length, an icon size's default and range, and each label's default
-- src/settings/labels setting by id, as the buff rows' are.
local GROUP_TITLE_MAX = 20
local GROUP_SIZE = { default = 30, min = 18, max = 56 }
local GROUP_LABELS = labeldefs.defaults(tileicon.AURA_LABELS)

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

-- The kind the settings of a custom group's entry save under, "buffs", "player" or "target", as its own row's do, and
-- what they save by: its icon, or an ability's key.
function savedauras.kindOf(entry)
  local kind, sprite = savedauras.debuffOf(entry)
  return kind or "buffs", sprite or entry
end

-- An icon map, { [tostring(sprite)] = value }, keeping entries whose key is a whole number, a sprite id or minus an
-- item id, or with keys an ability key such as DEFENCE_RESONANCE, and whose value passes valid.
local function readMap(saved, valid, keys)
  local out = {}
  for sprite, value in pairs(util.tableOr(saved)) do
    local n = math.tointeger(tonumber(sprite))
    local key = n and tostring(n) or keys and type(sprite) == "string" and sprite:match("^%u[%u%d_]*$")
    if key and valid(value) then
      out[key] = value
    end
  end
  return out
end

-- The style colours saved, { [style] = rgb }, keeping only the styles src/settings/style colours.
local function readStyleColours(saved)
  saved = util.tableOr(saved)
  local out = {}
  for name in pairs(style.STYLE_COLOURS) do
    out[name] = fields.rgb(saved[name])
  end
  return out
end

local function isChoice(value)
  return type(value) == "boolean" or value == "seen"
end

local function isTable(value)
  return type(value) == "table"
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
  for _, sprite in ipairs(util.tableOr(saved)) do
    local n = math.tointeger(sprite)
    if n ~= nil and not seen[n] then
      seen[n] = true
      out[#out + 1] = n
    end
  end
  return out
end

-- The rules of each kind's icons and of abilities by key, { [kind] = { [tostring(sprite)] = rule } }, leaving out
-- those that show with any weapon.
local function readRules(saved)
  saved = util.tableOr(saved)
  local out = {}
  for kind in pairs(ORDER_KEYS) do
    out[kind] = readMap(saved[kind], isTable, true)
    for sprite, rule in pairs(out[kind]) do
      rule = showrules.with(showrules.read(rule), "show", "always")
      out[kind][sprite] = not showrules.anyWeapon(rule) and rule or nil
    end
  end
  return out
end

-- The families a profile keeps up, { families }: the ids of families listed, each once.
local function readMissing(saved)
  local out = { families = {} }
  local listed = {}
  for _, familyID in ipairs(util.tableOr(util.tableOr(saved).families)) do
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
  for familyID, member in pairs(util.tableOr(saved)) do
    for _, of in ipairs(families.of(math.tointeger(member))) do
      if of == familyID then
        out[familyID] = math.tointeger(member)
      end
    end
  end
  return out
end

local function groupTitle(value)
  return util.title(value, GROUP_TITLE_MAX)
end

-- An icon size within GROUP_SIZE, or nil when value is not a whole number.
local function groupSize(value)
  local size = math.tointeger(value)
  return size and util.whole(clamp(size, GROUP_SIZE.min, GROUP_SIZE.max))
end

-- A custom group's entries: whole numbers, ability keys such as "DEFENCE_RESONANCE" and debuffEntry strings, each
-- once.
local function readEntries(saved)
  local out = {}
  for _, entry in ipairs(util.tableOr(saved)) do
    local key = type(entry) == "string" and (entry:match("^%u[%u%d_]*$") or savedauras.debuffOf(entry) and entry)
    local value = key or math.tointeger(entry)
    if value ~= nil and util.indexOf(out, value) == nil then
      out[#out + 1] = value
    end
  end
  return out
end

-- A custom group's record from saved: { name, title, sprites, size, labels, timers, on }, or nil when saved has no
-- number. sprites lists its buffs as sprite ids, minus item ids, or the cooldown keys of abilities whose buff it
-- shows, and its debuffs as debuffEntry strings, and on is whether it shows on the HUD.
local function readGroup(saved)
  local number = type(saved) == "table" and math.tointeger(saved.id)
  if not number or number < 1 then
    return nil
  end
  local sprites = readEntries(saved.sprites)
  local record = {
    name = "buffs" .. number,
    title = groupTitle(saved.title) or ("Group " .. number),
    sprites = sprites,
    size = groupSize(saved.size) or GROUP_SIZE.default,
    labels = labels.read(saved.labels, GROUP_LABELS),
    timers = timerbars.read(saved.timers),
    on = saved.on ~= false,
  }
  return record
end

-- The custom groups from saved, each once by number.
local function readGroups(saved)
  local out = {}
  local taken = {}
  for _, entry in ipairs(util.tableOr(saved)) do
    local record = readGroup(entry)
    if record ~= nil and not taken[record.name] then
      taken[record.name] = true
      out[#out + 1] = record
    end
  end
  return out
end

-- Each src/data/aurarows row's src/settings/timerbars record from saved.
local function readTimers(saved)
  saved = util.tableOr(saved)
  local out = {}
  for _, row in ipairs(aurarows) do
    out[row.name] = timerbars.read(saved[row.name], row.debuff and timerbars.DEBUFFS)
  end
  return out
end

-- The bar colours saved in store by key: get(key) gives the one shown or nil, and set(key, rgb, preview) saves one, as
-- setAuraColour does, and returns whether it changed.
local function readColours(store)
  local colours, previews = readMap(store.get("auraColours"), fields.rgb, true), {}
  local function get(key)
    return previews[key] or colours[key]
  end
  return get,
    function(key, rgb, preview)
      if rgb ~= nil and not fields.rgb(rgb) then
        return false
      end
      if preview then
        local shown = get(key)
        previews[key] = rgb
        return get(key) ~= shown
      end
      if colours[key] == rgb and previews[key] == nil then
        return false
      end
      colours[key], previews[key] = rgb, nil
      store.set("auraColours", colours)
      return true
    end
end

-- The src/settings/tileicons of the buffs and debuffs, each a record by the key of its bar colour, saved in store, and
-- those records by key.
local function readIcons(store)
  local icons = {}
  for key, art in pairs(readMap(store.get("auraIcons"), isTable, true)) do
    icons[key] = tileicon.read(art)
  end
  return tileicons.new(icons, nil, function(preview)
    if not preview then
      local out = {}
      for key, art in pairs(icons) do
        out[key] = tileicon.saving(art)
      end
      store.set("auraIcons", out)
    end
  end),
    icons
end

-- Loads the aura choices from store, dropping malformed entries.
function savedauras.load(store)
  local auras = readMap(store.get("auras"), isCategory)
  local tracked = {}
  for kind, key in pairs(TRACKED_KEYS) do
    tracked[kind] = readMap(store.get(key), isChoice)
  end
  local keepUp = readMap(store.get("keepUp"), isTrue, true)
  local orders = {}
  for kind, key in pairs(ORDER_KEYS) do
    orders[kind] = readOrder(store.get(key))
  end
  local rules = readRules(store.get("auraRules"))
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

  -- { [tostring(sprite)] = true } for each buff of no src/data/families family, or ability by key, that keeps a tile
  -- while missing.
  function s.keepUp()
    return keepUp
  end

  -- Whether sprite, or a custom group's entry, keeps a tile while missing: its family, the first it belongs to, such
  -- as Overload for an elder overload salve, or for a buff of no family the buff itself.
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

  -- { families }: the src/data/families ids whose missing tiles the upkeep row shows once seen. Read only; holders
  -- keep it, as setMissingBuffs changes it in place.
  function s.missingBuffs()
    return missing
  end

  function s.setMissingBuffs(list)
    missing.families = readMissing({ families = list }).families
    store.set("missingBuffs", { families = missing.families })
  end

  -- { [family] = member }: the member of each src/data/families family that showed last, by family id. Read only.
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

  -- The src/track/showrules rule of kind's icon for sprite, "buffs", "target" or "player", or of an ability by key,
  -- which names the weapons it shows with. Read only.
  function s.auraRule(kind, sprite)
    return rules[kind][tostring(sprite)] or anyWeapon
  end

  function s.setAuraRule(kind, sprite, rule)
    rules[kind][tostring(sprite)] = not showrules.anyWeapon(rule) and rule or nil
    store.set("auraRules", rules)
  end

  local colourOf, setColour = readColours(store)
  -- Bar colours shown while a colour drag previews them, by style, until the next save.
  local previewStyles = {}

  -- The key the bar colour of a sprite, an ability key or a debuffEntry is saved under: a debuff's is its icon's, so
  -- a custom group shares it with the debuff's own row.
  local function colourKey(entry)
    local _, key = savedauras.kindOf(entry)
    return tostring(key)
  end

  -- The bar colour picked for the buff under sprite, 0xRRGGBB, or nil for none. Read only.
  function s.auraColour(sprite)
    return colourOf(colourKey(sprite))
  end

  -- Saves the bar colour of the buff under sprite, nil for the row's, or with preview shows it until the next save
  -- without saving it, as a colour drag does before its release, a nil preview showing the saved one again. Returns
  -- whether it changed.
  function s.setAuraColour(sprite, rgb, preview)
    return setColour(colourKey(sprite), rgb, preview)
  end

  local changedIcons, icons = readIcons(store)

  -- How the player changed the icon of an entry, or nil. The HUD asks for each icon on each tick. Read only.
  function s.auraIcon(entry)
    return next(icons) ~= nil and changedIcons.get(colourKey(entry)) or nil
  end

  -- Saves the "background", "border", "text" or "labels" of an entry's icon, or setting as its own for label id, a
  -- tileicon AURA_LABELS one, nil for its row's or its game name, or with preview shows it. Both return whether it
  -- changed.
  function s.setAuraIcon(entry, field, value, preview)
    return changedIcons.set(colourKey(entry), field, value, preview)
  end
  function s.setAuraIconLabel(entry, id, setting, preview)
    return changedIcons.setLabel(colourKey(entry), id, setting, preview)
  end

  -- The bar colour of a combat style, one of src/settings/style's STYLE_COLOURS names: the one saved or the game's.
  function s.styleColour(name)
    return previewStyles[name] or styleColours[name] or style.STYLE_COLOURS[name]
  end

  -- Saves a combat style's bar colour, or with preview shows it until the next save. Returns whether it changed.
  function s.setStyleColour(name, rgb, preview)
    if style.STYLE_COLOURS[name] == nil or not fields.rgb(rgb) then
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

  -- Saves each row's src/settings/timerbars record, keeping only what differs from the defaults.
  local rowEdit = edits.new(function()
    local out = {}
    for _, row in ipairs(aurarows) do
      out[row.name] = timerbars.saving(timers[row.name], row.debuff and timerbars.DEBUFFS)
    end
    store.set("auraTimers", out)
  end)

  local function groupOf(name)
    for i, group in ipairs(groups) do
      if group.name == name then
        return group, i
      end
    end
  end

  -- Saves the custom groups, each with only what differs from the defaults.
  local groupEdit = edits.new(function()
    local out = {}
    for i, group in ipairs(groups) do
      local entry = { id = savedauras.groupNumber(group.name), title = group.title, sprites = group.sprites }
      if group.size ~= GROUP_SIZE.default then
        entry.size = group.size
      end
      entry.timers = timerbars.saving(group.timers)
      if not group.on then
        entry.on = false
      end
      entry.labels = labels.saving({ labels = group.labels }, GROUP_LABELS).labels
      out[i] = entry
    end
    store.set("buffGroups", out)
  end)

  -- The src/settings/timerbars record of row, an aura row's or custom group's name, or nil for none. Read only.
  function s.auraTimers(row)
    local group = groupOf(row)
    return group and group.timers or timers[row]
  end

  -- The background or border, by field, of an icon in row, or in none for nil, that has none of its own. kind is
  -- "player" or "target" for a debuff's icon, which takes the border of its kind's row where a custom group sets none.
  function s.rowTile(row, field, kind)
    local record, home = s.auraTimers(row), DEBUFF_ROWS[kind]
    if home ~= nil and field == "border" and (record == nil or record.border == "default") then
      record = timers[home]
    end
    return timerbars.tile(record, field, home ~= nil)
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

  -- Whether a custom group that is on holds the buff under sprite.
  function s.inBuffGroup(sprite)
    for _, group in ipairs(groups) do
      if group.on and util.indexOf(group.sprites, sprite) ~= nil then
        return true
      end
    end
    return false
  end

  -- Whether a custom group that is on holds a debuff you inflict, which needs the target read.
  function s.buffGroupsReadTarget()
    if targetVersion ~= groupEdit.version() then
      targetVersion, readsTarget = groupEdit.version(), false
      for _, group in ipairs(groups) do
        for _, entry in ipairs(group.on and group.sprites or {}) do
          readsTarget = readsTarget or savedauras.debuffOf(entry) == "target"
        end
      end
    end
    return readsTarget
  end

  s.buffGroupsVersion = groupEdit.version

  -- Adds an empty custom group after the others, named Group and its number. Returns its name.
  function s.addBuffGroup()
    local number = 0
    for _, group in ipairs(groups) do
      number = math.max(number, savedauras.groupNumber(group.name))
    end
    local group = readGroup({ id = number + 1 })
    groups[#groups + 1] = group
    groupEdit.changed()
    return group.name
  end

  -- Renames custom group name. Returns whether it took the title: an empty one is refused.
  function s.renameBuffGroup(name, title)
    local group = groupOf(name)
    title = groupTitle(title)
    if group == nil or title == nil then
      return false
    end
    groupEdit.put(name, group, "title", title)
    return true
  end

  -- Moves custom group name to index in the list. Returns whether it moved.
  function s.moveBuffGroup(name, index)
    local group, from = groupOf(name)
    index = from and util.whole(clamp(index, 1, #groups))
    if from == nil or index == from then
      return false
    end
    table.remove(groups, from)
    table.insert(groups, index, group)
    groupEdit.changed()
    return true
  end

  -- Deletes custom group name with its buffs and settings. Returns whether it was deleted.
  function s.deleteBuffGroup(name)
    local _, at = groupOf(name)
    if at == nil then
      return false
    end
    table.remove(groups, at)
    groupEdit.changed()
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
    groupEdit.changed()
    return true
  end

  -- Sets the order of custom group name's buffs, list holding each of them once.
  function s.setBuffGroupOrder(name, list)
    local group = groupOf(name)
    if group ~= nil then
      group.sprites = readEntries(list)
      groupEdit.changed()
    end
  end

  -- Turns custom group name on or off the HUD, saving only a change.
  function s.setBuffGroupOn(name, on)
    groupEdit.put(name, groupOf(name), "on", on)
  end

  -- Saves custom group name's icon size, clamped to GROUP_SIZE.
  function s.setBuffGroupSize(name, size)
    groupEdit.put(name, groupOf(name), "size", groupSize(size))
  end

  -- Saves one field of custom group name's label id, a tileicon AURA_LABELS one, or with preview shows it, and returns
  -- whether it changed, as edits.put.
  function s.setBuffGroupLabel(name, id, field, value, preview)
    local group = groupOf(name)
    return groupEdit.put("labels", group and group.labels[id], field, labels.check(field, value), preview)
  end

  -- Puts custom group name's labels back to their defaults.
  function s.resetBuffGroupLabels(name)
    local group = groupOf(name)
    if group ~= nil then
      group.labels = labels.read(nil, GROUP_LABELS)
      groupEdit.changed()
    end
  end

  -- Saves one field of row's src/settings/timerbars record, or with preview shows it, and returns whether it changed,
  -- as edits.put.
  function s.setAuraTimer(row, field, value, preview)
    local edit = groupOf(row) and groupEdit or rowEdit
    return edit.put("timers", s.auraTimers(row), field, timerbars.check(field, value), preview)
  end

  return s
end

return savedauras
