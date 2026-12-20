-- Saved ammo icon and ammo text: whether each shows, its look, when it shows and its labels, under one key. Pure:
-- reads and writes go through a store with get(key) and set(key, table), so specs use a fake.
local labels = require("src/labels")
local showrules = require("src/showrules")
local styling = require("src/style")
local util = require("src/util")

local savedammo = {}

savedammo.KEY = "ammo"
savedammo.ELEMENTS = {
  { id = "icon", label = "Icon", element = "ammoIcon" },
  { id = "text", label = "Text", element = "ammoText" },
}
-- Where the icon's name goes.
savedammo.NAMES = {
  { id = "under", label = "Under the icon" },
  { id = "beside", label = "Beside it" },
  { id = "on", label = "On the icon" },
  { id = "none", label = "None" },
}
-- How the stacks show.
savedammo.STACKS = {
  { id = "number", label = "Number" },
  { id = "blocks", label = "Blocks" },
  { id = "off", label = "Off" },
}
savedammo.ICON_SIZE = { min = 24, max = 80 }
-- Each label of the icon and its default: on the icon, the name along the bottom, the stacks top right and the
-- earned buff's time in the middle. The text draws in its name label's size and colour.
local function label(id, name, place)
  return { id = id, label = name, default = { on = true, place = place, x = 0, y = 0, size = "hud", colour = "hud" } }
end
savedammo.LABELS = { label("name", "Name", 8), label("stacks", "Stacks", 3), label("earned", "Earned buff time", 5) }
local LABEL_DEFAULTS = {}
for _, def in ipairs(savedammo.LABELS) do
  LABEL_DEFAULTS[def.id] = def.default
end

-- Which edge of the text stays still as it grows: its left, its middle or its right.
savedammo.ALIGNS = {
  { id = "left", label = "Left" },
  { id = "centre", label = "Centre" },
  { id = "right", label = "Right" },
}

local DEFAULTS = {
  icon = { on = false, size = 45, name = "on", stacks = "number", short = true },
  text = { on = false, stacks = "number", short = false, align = "left" },
}

local function optionOf(list)
  return function(value)
    return styling.find(list, value) and value or nil
  end
end

local function isBoolean(value)
  if type(value) == "boolean" then
    return value
  end
end

-- Each setting's check, taking a stored or chosen value and returning it as the element holds it, or nil.
local CHECKS = {
  on = isBoolean,
  short = isBoolean,
  name = optionOf(savedammo.NAMES),
  stacks = optionOf(savedammo.STACKS),
  align = optionOf(savedammo.ALIGNS),
  size = function(value)
    local limits = savedammo.ICON_SIZE
    return type(value) == "number" and util.whole(clamp(value, limits.min, limits.max)) or nil
  end,
  rule = function(value)
    local rule = showrules.read(value)
    return rule.show ~= "never" and rule or nil
  end,
}

local function readLabels(saved)
  saved = type(saved) == "table" and saved or {}
  local out = {}
  for _, def in ipairs(savedammo.LABELS) do
    out[def.id] = labels.read(saved[def.id], def.default)
  end
  return out
end

-- An element's settings from saved, a stored table or nil, with each missing or malformed one at its default.
local function readElement(saved, id)
  saved = type(saved) == "table" and saved or {}
  local out = { rule = showrules.read(nil), labels = readLabels(saved.labels) }
  for field, value in pairs(DEFAULTS[id]) do
    out[field] = value
  end
  for field in pairs(out) do
    local check = CHECKS[field]
    local value = check and check(saved[field])
    if value ~= nil then
      out[field] = value
    end
  end
  return out
end

-- Loads the icon's and the text's settings from store.
function savedammo.load(store)
  local saved = store.get(savedammo.KEY)
  saved = type(saved) == "table" and saved or {}
  local elements = {}
  for _, def in ipairs(savedammo.ELEMENTS) do
    elements[def.id] = readElement(saved[def.id], def.id)
  end
  -- Saves both elements, each one's labels as only what differs from their defaults.
  local function save()
    local saving = {}
    for id, element in pairs(elements) do
      saving[id] = labels.saving(element, LABEL_DEFAULTS)
    end
    store.set(savedammo.KEY, saving)
  end

  local s = {}

  -- { icon, text }, each { on, stacks, short, rule, labels } and the icon's size and name. Read only.
  function s.ammo()
    return elements
  end

  -- Saves one of an element's settings. A value its check refuses changes nothing.
  function s.setAmmo(id, field, value)
    value = CHECKS[field](value)
    if value == nil or value == elements[id][field] then
      return
    end
    elements[id][field] = value
    save()
  end

  -- Saves one field of an element's label, or with preview shows it until the next save without saving it, as a
  -- colour drag does before its release. Returns whether it changed, or saved a previewed value.
  local previewed = false
  function s.setAmmoLabel(id, labelID, field, value, preview)
    local setting = elements[id].labels[labelID]
    value = labels.check(field, value)
    if value == nil or value == setting[field] and (preview or not previewed) then
      return false
    end
    setting[field] = value
    previewed = preview == true
    if not preview then
      save()
    end
    return true
  end

  function s.resetAmmoLabels(id)
    elements[id].labels = readLabels(nil)
    save()
  end

  function s.resetAmmo()
    for _, def in ipairs(savedammo.ELEMENTS) do
      elements[def.id] = readElement(nil, def.id)
    end
    save()
  end

  return s
end

return savedammo
