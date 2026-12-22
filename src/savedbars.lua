-- Saved resource bars: whether each src/bardefs bar is on, its look, labels and when it shows, under one key, and
-- under "seenBars", shared by every profile, which untilWorn bars' items have been worn. Pure: reads and writes go
-- through a store with get(key) and set(key, table), so specs use a fake.
local bardefs = require("src/bardefs")
local edits = require("src/edits")
local labels = require("src/labels")
local showrules = require("src/showrules")
local styling = require("src/style")
local util = require("src/util")

local savedbars = {}

savedbars.KEY = "resourceBars"
local KEY = savedbars.KEY
-- A bar's shading: the Style page's, or one of its own.
savedbars.TEXTURES = {
  { id = "hud", label = "Match HUD" },
  { id = "flat", label = "Flat" },
  { id = "vertical", label = "Vertical" },
  { id = "horizontal", label = "Horizontal" },
}

local function inRange(value, limits)
  return type(value) == "number" and util.whole(clamp(value, limits.min, limits.max)) or nil
end

local function isBoolean(value)
  if type(value) == "boolean" then
    return value
  end
end

local function optionOf(list)
  return function(value)
    return styling.find(list, value) and value or nil
  end
end

local function colour(value)
  if type(value) == "number" then
    local rgb = math.tointeger(value)
    return rgb and rgb >= 0 and rgb <= 0xFFFFFF and rgb or nil
  end
  return styling.find(styling.BAR_COLOURS, value) and value or nil
end

-- Each setting's check, taking a stored or chosen value for a bar and returning it as the bar holds it, or nil.
-- src/savedparty reads its colours and fonts with them too.
local CHECKS = {
  on = isBoolean,
  match = function(value, def)
    if value == "parent" or value == false or value == true and def.name ~= "resource" then
      return value
    end
  end,
  hideEmpty = isBoolean,
  keep = isBoolean,
  rule = function(value)
    local rule = type(value) == "table" and showrules.read(value)
    return rule and rule.show ~= "never" and rule or nil
  end,
  width = function(value)
    return inRange(value, bardefs.WIDTH)
  end,
  height = function(value, def)
    return inRange(value, bardefs.HEIGHTS[def.kind])
  end,
  colour = colour,
  goldColour = colour,
  changeColour = colour,
  timerColour = colour,
  cooldownColour = colour,
  texture = optionOf(savedbars.TEXTURES),
  font = function(value)
    return (value == "hud" or styling.find(styling.FAMILIES, value)) and value or nil
  end,
  shape = optionOf(bardefs.SHAPES),
  changeWhen = optionOf(bardefs.CHANGES),
  changeAt = function(value, def)
    return inRange(value, { min = 0, max = def.max or 100 })
  end,
}

savedbars.CHECKS = CHECKS

-- A bar's labels from saved, a stored bar, over defaults, a src/bardefs bar's labels. A bar saved before labels had
-- settings kept whether its value showed under text and the size of every label under textSize.
local function readLabels(saved, defaults)
  local own = util.tableOr(saved.labels)
  local out = {}
  for id, default in pairs(defaults) do
    local legacy = { size = labels.check("size", saved.textSize) }
    if id == "value" then
      legacy.on = labels.check("on", saved.text)
    end
    out[id] = labels.read(own[id], labels.read(legacy, default))
  end
  return out
end

local function readBar(saved, def)
  saved = util.tableOr(saved)
  local bar = bardefs.defaults(def.name)
  for field in pairs(bar) do
    if field == "labels" then
      bar.labels = readLabels(saved, bar.labels)
    else
      local value = CHECKS[field](saved[field], def)
      if value ~= nil then
        bar[field] = value
      end
    end
  end
  return bar
end

-- Loads the resource bars from store, reading an unknown or malformed setting as its default.
function savedbars.load(store)
  local saved = util.tableOr(store.get(KEY))
  local bars = {}
  for _, def in ipairs(bardefs.BARS) do
    bars[def.name] = readBar(saved[def.name], def)
  end
  local seen = util.tableOr(store.get("seenBars"))

  -- Saves every bar, each bar's labels as only what differs from its defaults.
  local function save()
    local out = {}
    for name, bar in pairs(bars) do
      out[name] = bar.labels and labels.saving(bar, bardefs.defaults(name).labels) or bar
    end
    store.set(KEY, out)
  end
  local edit = edits.new(save)

  local s = {}

  -- { [name] = settings } of every resource bar. Read only.
  function s.bars()
    return bars
  end

  s.barsVersion = edit.version

  -- Shows value for one of name's settings until the next save. A value its check refuses, or a setting the bar does
  -- not have, changes nothing.
  function s.previewBar(name, field, value)
    local bar = bars[name]
    edit.put(name, bar[field] ~= nil and bar or nil, field, CHECKS[field](value, bardefs.BY_NAME[name]), true)
  end

  -- Saves one of name's settings.
  function s.setBar(name, field, value)
    s.previewBar(name, field, value)
    save()
  end

  -- Saves one field of name's label id, or with preview shows it, and returns whether it changed, as edits.put.
  function s.setBarLabel(name, id, field, value, preview)
    local own = bars[name].labels
    return edit.put("labels", own and own[id], field, labels.check(field, value), preview)
  end

  -- Puts name's labels back to their defaults.
  function s.resetBarLabels(name)
    bars[name].labels = bardefs.defaults(name).labels
    edit.changed()
  end

  -- { [name] = true } for each untilWorn bar whose item has been worn, shared by every profile. Read only.
  function s.seenBars()
    return seen
  end

  -- Records that name's item has been worn, saving only the first time.
  function s.seeBar(name)
    if seen[name] ~= true then
      seen[name] = true
      store.set("seenBars", seen)
    end
  end

  function s.resetBar(name)
    bars[name] = bardefs.defaults(name)
    edit.changed()
  end

  return s
end

return savedbars
