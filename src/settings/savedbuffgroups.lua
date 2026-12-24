-- The custom buff groups the player made, each { name, title, sprites, size, labels, timers, on }, with src/settings/
-- savedauras' store, whose functions these join. Pure.
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedbuffgroups = {}

savedbuffgroups.TITLE_MAX = 20
local TITLE_MAX = savedbuffgroups.TITLE_MAX

-- A custom buff group's settings: its title, its icons' size and whether it shows on the HUD, and each label's default
-- src/settings/labels setting by id, as the buff rows' are.
local GROUP = {
  title = {
    check = function(value)
      return util.title(value, TITLE_MAX)
    end,
  },
  size = fields.number({ min = 18, max = 56 }, 30),
  on = fields.bool(true),
}
local GROUP_LABELS = labeldefs.defaults(tileicon.AURA_LABELS)

-- The number in a custom buff group's element name, such as 2 for "buffs2", or nil for any other name.
function savedbuffgroups.groupNumber(name)
  return type(name) == "string" and math.tointeger(tonumber(name:match("^buffs(%d+)$"))) or nil
end

-- What a custom buff group holds a debuff by: its kind, "player" for one on you or "target" for one you inflict, and
-- its icon, a sprite id or minus an item id, such as "target:14310".
function savedbuffgroups.debuffEntry(kind, sprite)
  return kind .. ":" .. sprite
end

-- The kind and icon a debuff's entry names, each worked out once, or nil for a buff's or an ability's.
local debuffs = {}
function savedbuffgroups.debuffOf(entry)
  local found = debuffs[entry]
  if found == nil then
    local kind, sprite = tostring(entry):match("^(%a+):(%-?%d+)$")
    found = (kind == "target" or kind == "player") and { kind = kind, sprite = math.tointeger(tonumber(sprite)) }
      or false
    debuffs[entry] = found
  end
  if found and found.sprite then
    return found.kind, found.sprite
  end
end

-- A custom group's entries: whole numbers, ability keys such as "DEFENCE_RESONANCE" and debuffEntry strings, each
-- once.
local function readEntries(saved)
  local out = {}
  for _, entry in ipairs(util.tableOr(saved)) do
    local key = type(entry) == "string" and (entry:match("^%u[%u%d_]*$") or savedbuffgroups.debuffOf(entry) and entry)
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
  local record = fields.read(GROUP, saved, { title = "Buff bar " .. number })
  record.name, record.sprites = "buffs" .. number, readEntries(saved.sprites)
  record.labels, record.timers = labels.read(saved.labels, GROUP_LABELS), timerbars.read(saved.timers)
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

-- Loads the custom groups from store.
function savedbuffgroups.load(store)
  local groups = readGroups(store.get("buffGroups"))
  -- Whether a custom group reads the target, and the groups' version that was worked out for.
  local readsTarget, targetVersion = false, nil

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
      local entry = labels.saving({ labels = group.labels, sprites = group.sprites }, GROUP_LABELS)
      for field, value in pairs(fields.saving(GROUP, group)) do
        entry[field] = value
      end
      entry.id, entry.timers = savedbuffgroups.groupNumber(group.name), timerbars.saving(group.timers)
      out[i] = entry
    end
    store.set("buffGroups", out)
  end)

  local s = {}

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

  -- Whether a custom group is on.
  function s.anyBuffGroup()
    for _, group in ipairs(groups) do
      if group.on then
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
          readsTarget = readsTarget or savedbuffgroups.debuffOf(entry) == "target"
        end
      end
    end
    return readsTarget
  end

  s.buffGroupsVersion = groupEdit.version

  -- Adds a custom group after the others with what settings, another's record or an empty table, holds. Returns its
  -- name.
  local function addNew(settings)
    local record = util.copy(settings)
    record.id = 1
    for _, group in ipairs(groups) do
      record.id = math.max(record.id, savedbuffgroups.groupNumber(group.name) + 1)
    end
    local group = readGroup(record)
    groups[#groups + 1] = group
    groupEdit.changed()
    return group.name
  end

  -- Adds an empty custom group, named Group and its number. Returns its name.
  function s.addBuffGroup()
    return addNew({})
  end

  -- Adds a copy of custom group name, buffs and settings included, and returns its name.
  function s.duplicateBuffGroup(name)
    local copy = util.copy(groupOf(name))
    copy.title = util.copyTitle(copy.title, TITLE_MAX)
    return addNew(copy)
  end

  -- Saves one of custom group name's settings, a GROUP field, and returns whether it changed, as edits.put. An empty
  -- title is refused.
  function s.setBuffGroup(name, field, value)
    return groupEdit.put(name, groupOf(name), field, GROUP[field].check(value))
  end

  -- Moves custom group name to index in the list. Returns whether it moved.
  function s.moveBuffGroup(name, index)
    local _, from = groupOf(name)
    local moved = util.move(groups, from, index)
    if moved then
      groupEdit.changed()
    end
    return moved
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

  -- Saves one field of custom group name's label id, a tileicon AURA_LABELS one, or with preview shows it, and returns
  -- whether it changed, as edits.put.
  function s.setBuffGroupLabel(name, id, field, value, preview)
    local group = groupOf(name)
    return groupEdit.put("labels", group and group.labels[id], field, labels.check(field, value), preview)
  end

  -- Saves one field of custom group name's src/settings/timerbars record, or with preview shows it, and returns whether
  -- it changed, as edits.put.
  function s.setBuffGroupTimer(name, field, value, preview)
    local group = groupOf(name)
    return groupEdit.put("timers", group and group.timers, field, timerbars.check(field, value), preview)
  end

  return s
end

return savedbuffgroups
