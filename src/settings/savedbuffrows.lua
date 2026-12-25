-- The buff rows the player added, which the options call buff bars, each { name, title, sprites, size, labels, timers,
-- on }. They share src/settings/savedbuffs' store, whose functions these join. Pure.
local edits = require("src/settings/edits")
local fields = require("src/settings/fields")
local labeldefs = require("src/lib/labeldefs")
local labels = require("src/settings/labels")
local tileicon = require("src/settings/tileicon")
local timerbars = require("src/settings/timerbars")
local util = require("src/lib/util")

local savedbuffrows = {}

savedbuffrows.TITLE_MAX = 20
local TITLE_MAX = savedbuffrows.TITLE_MAX

-- An added row's settings: its title, its icons' size and whether it shows on the HUD, and each label's default
-- src/settings/labels setting by id, as the built-in rows' are.
local SETTINGS = {
  title = {
    check = function(value)
      return util.title(value, TITLE_MAX)
    end,
  },
  size = fields.number({ min = 18, max = 56 }, 30),
  on = fields.bool(true),
}
local LABEL_DEFAULTS = labeldefs.defaults(tileicon.BUFF_LABELS)

-- The number in an added row's element name, such as 2 for "buffs2", or nil for any other name.
function savedbuffrows.rowNumber(name)
  return type(name) == "string" and math.tointeger(tonumber(name:match("^buffs(%d+)$"))) or nil
end

-- What an added row holds a debuff by: its kind, "player" for one on you or "target" for one you inflict, and
-- its icon, a sprite id or minus an item id, such as "target:14310".
function savedbuffrows.debuffEntry(kind, sprite)
  return kind .. ":" .. sprite
end

-- The kind and icon a debuff's entry names, each worked out once, or nil for a buff's or an ability's.
local debuffs = {}
function savedbuffrows.debuffOf(entry)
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

-- An added row's entries: whole numbers, ability keys such as "DEFENCE_RESONANCE" and debuffEntry strings, each once.
local function readEntries(saved)
  local out = {}
  for _, entry in ipairs(util.tableOr(saved)) do
    local key = type(entry) == "string" and (entry:match("^%u[%u%d_]*$") or savedbuffrows.debuffOf(entry) and entry)
    local value = key or math.tointeger(entry)
    if value ~= nil and util.indexOf(out, value) == nil then
      out[#out + 1] = value
    end
  end
  return out
end

-- An added row's record from saved: { name, title, sprites, size, labels, timers, on }, or nil when saved has no
-- number. sprites lists its buffs as sprite ids, minus item ids, or the cooldown keys of abilities whose buff it
-- shows, and its debuffs as debuffEntry strings, and on is whether it shows on the HUD.
local function readRow(saved)
  local number = type(saved) == "table" and math.tointeger(saved.id)
  if not number or number < 1 then
    return nil
  end
  local record = fields.read(SETTINGS, saved, { title = "Buff bar " .. number })
  record.name, record.sprites = "buffs" .. number, readEntries(saved.sprites)
  record.labels, record.timers = labels.read(saved.labels, LABEL_DEFAULTS), timerbars.read(saved.timers)
  return record
end

-- The added rows from saved, each once by number.
local function readRows(saved)
  local out = {}
  local taken = {}
  for _, entry in ipairs(util.tableOr(saved)) do
    local record = readRow(entry)
    if record ~= nil and not taken[record.name] then
      taken[record.name] = true
      out[#out + 1] = record
    end
  end
  return out
end

-- Loads the added rows from store, whose key calls them buffGroups.
function savedbuffrows.load(store)
  local rows = readRows(store.get("buffGroups"))
  -- Whether an added row reads the target, and the rows' version that was worked out for.
  local readsTarget, targetVersion = false, nil

  local function rowOf(name)
    for i, row in ipairs(rows) do
      if row.name == name then
        return row, i
      end
    end
  end

  -- Saves the added rows, each with only what differs from the defaults.
  local edit = edits.new(function()
    local out = {}
    for i, row in ipairs(rows) do
      local entry = labels.saving({ labels = row.labels, sprites = row.sprites }, LABEL_DEFAULTS)
      for field, value in pairs(fields.saving(SETTINGS, row)) do
        entry[field] = value
      end
      entry.id, entry.timers = savedbuffrows.rowNumber(row.name), timerbars.saving(row.timers)
      out[i] = entry
    end
    store.set("buffGroups", out)
  end)

  local s = {}

  -- The added rows' element names, in the order the player put them in.
  function s.addedBuffRowNames()
    local names = {}
    for i, row in ipairs(rows) do
      names[i] = row.name
    end
    return names
  end

  -- The record of the added row called name, or nil for a built-in one. Read only.
  function s.addedBuffRow(name)
    return (rowOf(name))
  end

  -- Whether an added row that is on holds the buff under sprite.
  function s.inAddedBuffRow(sprite)
    for _, row in ipairs(rows) do
      if row.on and util.indexOf(row.sprites, sprite) ~= nil then
        return true
      end
    end
    return false
  end

  -- Whether an added row is on.
  function s.anyAddedBuffRow()
    for _, row in ipairs(rows) do
      if row.on then
        return true
      end
    end
    return false
  end

  -- Whether an added row that is on holds a debuff you inflict, which needs the target read.
  function s.addedBuffRowsReadTarget()
    if targetVersion ~= edit.version() then
      targetVersion, readsTarget = edit.version(), false
      for _, row in ipairs(rows) do
        for _, entry in ipairs(row.on and row.sprites or {}) do
          readsTarget = readsTarget or savedbuffrows.debuffOf(entry) == "target"
        end
      end
    end
    return readsTarget
  end

  s.addedBuffRowsVersion = edit.version

  -- Adds a row after the others with what settings, another's record or an empty table, holds. Returns its name.
  local function addNew(settings)
    local record = util.copy(settings)
    record.id = 1
    for _, row in ipairs(rows) do
      record.id = math.max(record.id, savedbuffrows.rowNumber(row.name) + 1)
    end
    local row = readRow(record)
    rows[#rows + 1] = row
    edit.changed()
    return row.name
  end

  -- Adds an empty row, titled Buff bar and its number. Returns its name.
  function s.addBuffRow()
    return addNew({})
  end

  -- Adds a copy of name's row, buffs and settings included, and returns its name.
  function s.duplicateBuffRow(name)
    local copy = util.copy(rowOf(name))
    copy.title = util.copyTitle(copy.title, TITLE_MAX)
    return addNew(copy)
  end

  -- Saves one of name's SETTINGS and returns whether it changed, as edits.put. An empty title is refused.
  function s.setBuffRow(name, field, value)
    return edit.put(name, rowOf(name), field, SETTINGS[field].check(value))
  end

  -- Moves name's row to index in the list. Returns whether it moved.
  function s.moveBuffRow(name, index)
    local _, from = rowOf(name)
    local moved = util.move(rows, from, index)
    if moved then
      edit.changed()
    end
    return moved
  end

  -- Deletes name's row with its buffs and settings. Returns whether it was deleted.
  function s.deleteBuffRow(name)
    local _, at = rowOf(name)
    if at == nil then
      return false
    end
    table.remove(rows, at)
    edit.changed()
    return true
  end

  -- Puts sprite, a sprite id, minus an item id, an ability key or a debuffEntry, in name's row, after its others, or
  -- takes it out. Returns whether that changed the row.
  function s.setInBuffRow(name, sprite, on)
    local row = rowOf(name)
    local at = row and util.indexOf(row.sprites, sprite)
    if row == nil or (at ~= nil) == on then
      return false
    end
    if on then
      row.sprites[#row.sprites + 1] = sprite
    else
      table.remove(row.sprites, at)
    end
    edit.changed()
    return true
  end

  -- Sets the order of what name's row holds, list holding each once.
  function s.setBuffRowOrder(name, list)
    local row = rowOf(name)
    if row ~= nil then
      row.sprites = readEntries(list)
      edit.changed()
    end
  end

  -- Saves one field of name's label id, a tileicon BUFF_LABELS one, or with preview shows it, and returns whether it
  -- changed, as edits.put.
  function s.setBuffRowLabel(name, id, field, value, preview)
    local row = rowOf(name)
    return edit.put("labels", row and row.labels[id], field, labels.check(field, value), preview)
  end

  -- Saves one field of name's src/settings/timerbars record, or with preview shows it, and returns whether it changed,
  -- as edits.put.
  function s.setBuffRowTimer(name, field, value, preview)
    local row = rowOf(name)
    return edit.put("timers", row and row.timers, field, timerbars.check(field, value), preview)
  end

  return s
end

return savedbuffrows
