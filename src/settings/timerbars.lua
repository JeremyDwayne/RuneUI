-- How a buff row, debuff row, custom buff group or cooldown bar shows: as icons, or as a list of timer bars with or
-- without each icon and name, thick with the name and time inside the bar or thin under them, sized, growing down or
-- up from where the list is placed, in a colour, longest at the bottom or the top. An aura row's bars take that one
-- colour, each buff's own, or the colour of each buff's combat style. A record holds every field;
-- saving keeps only those that differ from the defaults, so a profile string stays short. Pure.
local fields = require("src/settings/fields")
local style = require("src/settings/style")

local timerbars = {}

timerbars.SHOWS = { { id = "icons", label = "Icons" }, { id = "bars", label = "Bars" } }
timerbars.STYLES = { { id = "thick", label = "Thick" }, { id = "thin", label = "Thin" } }
timerbars.GROWS = { { id = "down", label = "Down" }, { id = "up", label = "Up" } }
-- The way an aura row's icons grow from the first, Default gathering them at the row's own end.
timerbars.ICON_GROWS = {
  { id = "default", label = "Default" },
  { id = "right", label = "Right" },
  { id = "left", label = "Left" },
  { id = "center", label = "Both ways" },
  { id = "down", label = "Down" },
  { id = "up", label = "Up" },
}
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
local SCHEMA = {
  show = fields.option(timerbars.SHOWS, "icons"),
  iconGrow = fields.option(timerbars.ICON_GROWS, "default"),
  icon = fields.bool(true),
  name = fields.bool(true),
  style = fields.option(timerbars.STYLES, "thick"),
  width = fields.rounded(timerbars.WIDTH, 250),
  height = fields.rounded(timerbars.HEIGHT, 20),
  grow = fields.option(timerbars.GROWS, "down"),
  colour = fields.colour(timerbars.COLOURS, "default"),
  colourBy = fields.option(timerbars.COLOUR_BY, "style"),
  longest = fields.bool(true),
}

-- value as field holds it, or nil when it is not one.
function timerbars.check(field, value)
  return SCHEMA[field] and SCHEMA[field].check(value)
end

-- A record from saved, a stored table or nil, with the default for each field missing or malformed.
function timerbars.read(saved)
  return fields.read(SCHEMA, saved)
end

-- The fields of record that differ from the defaults, or nil when none do.
function timerbars.saving(record)
  return fields.saving(SCHEMA, record)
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
