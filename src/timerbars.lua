-- How a buff row, debuff row, custom buff group or cooldown bar shows: as icons, or as a list of timer bars with or
-- without each icon and name, thick with the name and time inside the bar or thin under them, sized, growing down or
-- up from where the list is placed, in a colour, longest at the bottom or the top. An aura row's bars take that one
-- colour, each buff's own, or the colour of each buff's combat style. A record holds every field;
-- saving keeps only those that differ from the defaults, so a profile string stays short. Pure.
local style = require("src/style")
local util = require("src/util")

local timerbars = {}

timerbars.SHOWS = { { id = "icons", label = "Icons" }, { id = "bars", label = "Bars" } }
timerbars.STYLES = { { id = "thick", label = "Thick" }, { id = "thin", label = "Thin" } }
timerbars.GROWS = { { id = "down", label = "Down" }, { id = "up", label = "Up" } }
timerbars.WIDTH = { min = 80, max = 400 }
timerbars.HEIGHT = { min = 12, max = 40 }
-- The bar colour Default reads as: blue for buffs and debuffs, steel for cooldowns.
timerbars.DEFAULT_RGB = { aura = 0x2a5fa8, cooldown = 0x8a96a3 }
timerbars.COLOURS = { { id = "default", label = "Default" }, table.unpack(style.COLOURS) }
timerbars.COLOUR_BY = {
  { id = "row", label = "One colour" },
  { id = "buff", label = "Per buff" },
  { id = "style", label = "By combat style" },
}
timerbars.FIELDS = { "show", "icon", "name", "style", "width", "height", "grow", "colour", "colourBy", "longest" }
local DEFAULTS = {
  show = "icons",
  icon = true,
  name = true,
  style = "thick",
  width = 250,
  height = 20,
  grow = "down",
  colour = "default",
  colourBy = "style",
  longest = true,
}

local function oneOf(list)
  return function(value)
    return style.find(list, value) and value or nil
  end
end

local function isBoolean(value)
  if type(value) == "boolean" then
    return value
  end
end

local function inRange(limits)
  return function(value)
    return type(value) == "number" and math.floor(clamp(value, limits.min, limits.max) + 0.5) or nil
  end
end

-- Each field's check, taking a stored or chosen value and returning it as a record holds it, or nil.
local CHECKS = {
  show = oneOf(timerbars.SHOWS),
  icon = isBoolean,
  name = isBoolean,
  style = oneOf(timerbars.STYLES),
  width = inRange(timerbars.WIDTH),
  height = inRange(timerbars.HEIGHT),
  grow = oneOf(timerbars.GROWS),
  colour = function(value)
    if type(value) == "number" then
      local rgb = math.tointeger(value)
      return rgb and rgb >= 0 and rgb <= 0xFFFFFF and rgb or nil
    end
    return oneOf(timerbars.COLOURS)(value)
  end,
  colourBy = oneOf(timerbars.COLOUR_BY),
  longest = isBoolean,
}

-- value as field holds it, or nil when it is not one.
function timerbars.check(field, value)
  local check = CHECKS[field]
  return check and check(value)
end

-- A record from saved, a stored table or nil, with the default for each field missing or malformed.
function timerbars.read(saved)
  saved = util.tableOr(saved)
  local record = {}
  for _, field in ipairs(timerbars.FIELDS) do
    local value = CHECKS[field](saved[field])
    if value == nil then
      value = DEFAULTS[field]
    end
    record[field] = value
  end
  return record
end

-- The fields of record that differ from the defaults, or nil when none do.
function timerbars.saving(record)
  local out = nil
  for _, field in ipairs(timerbars.FIELDS) do
    if record[field] ~= DEFAULTS[field] then
      out = out or {}
      out[field] = record[field]
    end
  end
  return out
end

-- Whether two records hold the same values.
function timerbars.same(a, b)
  for _, field in ipairs(timerbars.FIELDS) do
    if a[field] ~= b[field] then
      return false
    end
  end
  return true
end

-- The rgb of a record's bar colour, Default reading as kind's, "aura" or "cooldown".
function timerbars.rgb(colour, kind)
  if type(colour) == "number" then
    return colour
  end
  local choice = style.find(style.COLOURS, colour)
  return choice and choice.rgb or timerbars.DEFAULT_RGB[kind]
end

return timerbars
