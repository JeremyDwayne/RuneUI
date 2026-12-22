-- The Buffs page's search, a src/options/aurasearch popup over every effect of a tab's kind the game defines, or of
-- every kind for a custom group, that puts what is picked in the group whose + opened it.
local aurasearch = require("src/options/aurasearch")
local bufftabs = require("src/options/bufftabs")
local presets = require("src/data/presets")
local savedauras = require("src/settings/savedauras")
local search = require("src/options/search")
local util = require("src/lib/util")

local buffsearch = {}

-- The line under an ability's row in a custom group's search, and each kind of debuff there with the words before its
-- line.
local ABILITY = "Its buff, whatever icon it shows"
local DEBUFFS = {
  { kind = "player", find = "debuff", tag = "Debuff on you" },
  { kind = "target", find = "target", tag = "Debuff you inflict" },
}

-- The rows for each damage reduction ability and each ability key in entries, a custom group's, held by key so their
-- buff shows whichever icon the game gives it, then rows without those with the same icons.
local function withAbilities(rows, entries, ability)
  local keys = { table.unpack(presets.DAMAGE_REDUCTION) }
  for _, entry in ipairs(entries) do
    local isKey = type(entry) == "string" and savedauras.debuffOf(entry) == nil
    if isKey and util.indexOf(keys, entry) == nil then
      keys[#keys + 1] = entry
    end
  end
  local out, byIcon = {}, {}
  for _, key in ipairs(keys) do
    local found = ability(key)
    if found.icon ~= nil and found.name ~= nil then
      byIcon[found.icon] = true
      out[#out + 1] =
        { key = key, sprite = found.icon, name = found.name, source = "Abilities", kind = "buff", subtitle = ABILITY }
    end
  end
  for _, row in ipairs(rows) do
    if not byIcon[row.sprite] then
      out[#out + 1] = row
    end
  end
  return out
end

-- rows with each wearable item row added whose icon none of them has.
local function withItems(rows, items)
  local listed = {}
  for _, row in ipairs(rows) do
    listed[row.sprite] = true
  end
  local out = { table.unpack(rows) }
  for _, row in ipairs(items) do
    if not listed[row.sprite] then
      out[#out + 1] = row
    end
  end
  return out
end

-- The popup w by h at x, y on window, for tab, src/options/buffspage's tab shown. Returns src/options/aurasearch's
-- functions, with open(def) adding to the tab's group def.
function buffsearch.create(window, x, y, w, h, tab)
  local saved = tab.saved
  -- The group def the open search adds to.
  local adding = nil

  -- The catalog's rows of kind, a src/options/search kind, with each of choices, that kind's saved choices by icon,
  -- it lacks.
  local function rowsOf(kind, choices)
    local seen = {}
    for key in pairs(choices) do
      seen[#seen + 1] = tonumber(key)
    end
    table.sort(seen)
    local rows = search.withSeen(tab.catalog, kind, seen, function(sprite)
      local info = tab.auraInfo(sprite)
      return info.name, info.info
    end)
    local out = {}
    for _, row in ipairs(rows) do
      if row.kind == kind then
        out[#out + 1] = row
      end
    end
    return out
  end

  local function buffRows()
    return withItems(rowsOf("buff", saved.auras()), tab.items())
  end

  -- Every buff, ability and debuff for a custom group holding entries, a debuff keyed by its entry.
  local function customRows(entries)
    local rows = withAbilities(buffRows(), entries, tab.ability)
    for _, debuff in ipairs(DEBUFFS) do
      for _, row in ipairs(rowsOf(debuff.find, saved.tracked(debuff.kind))) do
        local copy = { key = savedauras.debuffEntry(debuff.kind, row.sprite), tag = debuff.tag }
        for field, value in pairs(row) do
          copy[field] = value
        end
        rows[#rows + 1] = copy
      end
    end
    return rows
  end

  local finder = aurasearch.create(window, x, y, w, h, {
    describe = tab.describe,
    -- A custom group builds its icons and bars on the HUD, so one more is refused once the game has no room for them.
    choose = function(row, on)
      local custom = adding.kind == "custom"
      if on and custom and not tab.room(1) then
        return "The game has no room for more icons"
      end
      bufftabs.track(saved, adding, custom and row.key or row.sprite, on)
      tab.changed()
    end,
    words = { pick = "Track", picked = "Tracked", none = "No effect matches" },
    sources = search.GROUPS,
  })

  local open = finder.open
  function finder.open(def)
    adding = def
    local find = tab.def.find
    local rows
    if def.kind == "custom" then
      rows = customRows(saved.buffGroup(def.value).sprites)
    elseif find.kind == "buff" then
      rows = buffRows()
    else
      rows = rowsOf(find.kind, saved.tracked(tab.def.id))
    end
    open({
      title = def.kind ~= "player" and def.kind ~= "target" and def.label or tab.def.label,
      empty = find.empty,
      kind = find.kind,
      rows = rows,
      tracked = function(row)
        return bufftabs.shows(saved, tab.def, row.key or row.sprite)
      end,
      count = function(tracked, all)
        return tracked .. " of " .. all .. " tracked"
      end,
    })
  end

  return finder
end

return buffsearch
