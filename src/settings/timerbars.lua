-- How a buff row, built in or added, or a cooldown bar shows: as icons, or as a list of timer bars with or without each
-- icon and name, thick with the name and time inside the bar or thin under them, sized, growing the way of a
-- src/lib/grows id from where the list is placed, in a colour, longest at the bottom or the top. A record holds every
-- field, and saving keeps only those that differ from the defaults. Pure.
--
-- A buff row's bars take that one colour, each buff's own, or the colour of each buff's combat style, and give their
-- icons a background and border, which a cooldown bar keeps beside its record instead. Both keep the
-- src/settings/alerts border and flash of their icons here.
local alerts = require("src/settings/alerts")
local fields = require("src/settings/fields")
local grows = require("src/lib/grows")
local style = require("src/settings/style")
local textures = require("src/data/textures")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")

local timerbars = {}

timerbars.SHOWS = { { id = "icons", label = "Icons" }, { id = "bars", label = "Bars" } }
timerbars.STYLES = { { id = "thick", label = "Thick" }, { id = "thin", label = "Thin" } }
-- Which of the buffs to keep up show: with a tile for each that is missing, only those running or only the tiles.
timerbars.SHOWN = {
  { id = "all", label = "All" },
  { id = "active", label = "Active" },
  { id = "missing", label = "Missing" },
}
-- The ways a buff row's icons grow from the first, Default gathering them at the row's own end, ten to a line.
local ICON_GROWS = { { id = "default", label = "Default" }, table.unpack(grows.ALL) }
-- The range of the icons, and of the bars, in a line where they grow in more than one.
timerbars.PER = { min = 1, max = 10 }
-- The range of the space between two icons, in pixels.
timerbars.GAP = { min = 0, max = 20 }
timerbars.WIDTH = { min = 80, max = 1000 }
timerbars.HEIGHT = { min = 12, max = 40 }
-- The bar colour Default reads as: blue for buffs and debuffs, steel for cooldowns.
timerbars.DEFAULT_RGB = { buff = 0x2a5fa8, cooldown = 0x8a96a3 }
timerbars.COLOURS = { { id = "default", label = "Default" }, table.unpack(style.COLOURS) }
timerbars.COLOUR_BY = {
  { id = "row", label = "One colour" },
  { id = "buff", label = "Buff" },
  { id = "style", label = "Combat style" },
}
local SCHEMA = {
  show = fields.option(timerbars.SHOWS, "icons"),
  shown = fields.option(timerbars.SHOWN, "all"),
  iconGrow = fields.option(ICON_GROWS, "default"),
  iconsPer = fields.number(timerbars.PER, 5),
  iconGap = fields.number(timerbars.GAP, 2),
  -- Whether each icon has a bar under it that drains.
  iconBar = fields.bool(false),
  icon = fields.bool(true),
  name = fields.bool(true),
  style = fields.option(timerbars.STYLES, "thick"),
  width = fields.number(timerbars.WIDTH, 250),
  height = fields.number(timerbars.HEIGHT, 20),
  grow = fields.option(grows.WAYS, "down"),
  barsPer = fields.number(timerbars.PER, 5),
  colour = fields.colour(timerbars.COLOURS, "default"),
  colourBy = fields.option(timerbars.COLOUR_BY, "style"),
  -- The texture over each bar, and its strength in percent.
  barTexture = fields.option(style.OWN_TEXTURES, "hud"),
  barTextureStrength = fields.strict(textures.STRENGTH, textures.START),
  longest = fields.bool(true),
  background = fields.colour({ "default" }, "default"),
  border = tileborder.field("default"),
  alertBorder = alerts.FIELDS.alertBorder,
  alertFlash = alerts.FIELDS.alertFlash,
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

-- The background or border, by field, that a buff row's record, nil for none, gives its icons. Default reads as
-- src/settings/tileicon's, with a black square border whatever Global settings picks, or as a debuff's border when
-- debuff is true, and so does an outer one, which goes round the row.
function timerbars.tile(record, field, debuff)
  local value = record and record[field] or "default"
  if value ~= "default" and not (field == "border" and value.outer) then
    return value
  end
  return debuff and field == "border" and tileborder.DEBUFF or tileicon.default(field, tileborder.HUD.square)
end

-- The rgb of a record's bar colour, Default reading as kind's, "buff" or "cooldown".
function timerbars.rgb(colour, kind)
  return style.colourRgb(colour, timerbars.DEFAULT_RGB[kind])
end

return timerbars
