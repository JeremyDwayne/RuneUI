-- How a buff row, debuff row, custom buff group or cooldown bar shows: as icons, or as a list of timer bars with or
-- without each icon and name, thick with the name and time inside the bar or thin under them, sized, growing the way
-- of a src/lib/grows id from where the list is placed, in a colour, longest at the bottom or the top. An aura row's
-- bars take that one colour, each buff's own, or the colour of each buff's combat style, and its icons a background and
-- border, which a cooldown bar keeps beside its record instead. A record holds every field, and saving keeps only those
-- that differ from the defaults. Pure.
local fields = require("src/settings/fields")
local grows = require("src/lib/grows")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")

local timerbars = {}

timerbars.SHOWS = { { id = "icons", label = "Icons" }, { id = "bars", label = "Bars" } }
timerbars.STYLES = { { id = "thick", label = "Thick" }, { id = "thin", label = "Thin" } }
-- The ways an aura row's icons grow from the first, Default gathering them in one line at the row's own end.
timerbars.ICON_GROWS = { { id = "default", label = "Default" }, table.unpack(grows.ALL) }
-- The range of the icons, and of the bars, in a line where they grow in more than one.
timerbars.PER = { min = 1, max = 10 }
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
  iconsPer = fields.rounded(timerbars.PER, 5),
  icon = fields.bool(true),
  name = fields.bool(true),
  style = fields.option(timerbars.STYLES, "thick"),
  width = fields.rounded(timerbars.WIDTH, 250),
  height = fields.rounded(timerbars.HEIGHT, 20),
  grow = fields.option(grows.WAYS, "down"),
  barsPer = fields.rounded(timerbars.PER, 5),
  colour = fields.colour(timerbars.COLOURS, "default"),
  colourBy = fields.option(timerbars.COLOUR_BY, "style"),
  longest = fields.bool(true),
  background = fields.colour({ "default" }, "default"),
  border = tileborder.field("default"),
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

-- The background or border, by field, that an aura row's record gives its icons, or nil for none. Default reads as
-- src/settings/tileicon's, with a square border whatever the Style page picks.
function timerbars.tile(record, field)
  local held = record and record[field] or "default"
  return held == "default" and tileicon.default(field, "square") or held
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
