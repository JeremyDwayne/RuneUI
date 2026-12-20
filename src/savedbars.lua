-- Saved resource bars: whether each src/bardefs bar is on, its look and when it shows, under one key. Pure: reads and
-- writes go through a store with get(key) and set(key, table), so specs use a fake.
local bardefs = require("src/bardefs")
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
-- An own text size in points.
savedbars.TEXT_SIZE = { min = 10, max = 19 }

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
-- src/savedparty reads its colours, fonts and text sizes with them too.
local CHECKS = {
  on = isBoolean,
  match = isBoolean,
  text = isBoolean,
  hideEmpty = isBoolean,
  rule = function(value)
    local rule = showrules.read(value)
    return rule.show ~= "never" and rule or nil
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
  texture = optionOf(savedbars.TEXTURES),
  textSize = function(value)
    return value == "hud" and value or inRange(value, savedbars.TEXT_SIZE)
  end,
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

local function readBar(saved, def)
  saved = type(saved) == "table" and saved or {}
  local bar = bardefs.defaults(def.name)
  for field in pairs(bar) do
    local value = CHECKS[field](saved[field], def)
    if value ~= nil then
      bar[field] = value
    end
  end
  return bar
end

-- Loads the resource bars from store, reading an unknown or malformed setting as its default.
function savedbars.load(store)
  local saved = store.get(KEY)
  saved = type(saved) == "table" and saved or {}
  local bars = {}
  for _, def in ipairs(bardefs.BARS) do
    bars[def.name] = readBar(saved[def.name], def)
  end
  local version = 0

  local function take(name, field, value)
    local bar = bars[name]
    value = CHECKS[field](value, bardefs.BY_NAME[name])
    if bar[field] == nil or value == nil or value == bar[field] then
      return
    end
    bar[field] = value
    version = version + 1
  end

  local s = {}

  -- { [name] = settings } of every resource bar. Read only.
  function s.bars()
    return bars
  end

  -- A number that changes with every change to a resource bar.
  function s.barsVersion()
    return version
  end

  -- Saves one of name's settings. A value its check refuses changes nothing.
  function s.setBar(name, field, value)
    take(name, field, value)
    store.set(KEY, bars)
  end

  -- Shows value until the next save without saving it, as a colour drag does before its release.
  s.previewBar = take

  function s.resetBar(name)
    bars[name] = bardefs.defaults(name)
    version = version + 1
    store.set(KEY, bars)
  end

  function s.resetBars()
    for name in pairs(bars) do
      bars[name] = bardefs.defaults(name)
    end
    version = version + 1
    store.set(KEY, bars)
  end

  return s
end

return savedbars
