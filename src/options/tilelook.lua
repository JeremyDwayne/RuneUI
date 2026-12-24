-- The options rows for how icons look: their background and border, and the border and flash that mark a buff or debuff
-- missing or running out. Those of a cooldown bar, a buff row, the ammo icon and a single icon are all made here.
local alerts = require("src/settings/alerts")
local colour = require("src/lib/colour")
local rows = require("src/options/rows")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local util = require("src/lib/util")

local tilelook = {}

local CLEAR = colour.with(0, 0)
local NONE = { id = "none", label = "None", rgb = CLEAR }
local WHITE = { id = "white", label = "White", rgb = 0xffffff }
local PLACEMENTS = { { id = false, label = "Inside" }, { id = true, label = "Outside" } }
local CORNERS = { { id = true, label = "Rounded" }, { id = false, label = "Square" } }

-- A border's size and, unless plain, which side of its icon's edge it is on and its corners, over the
-- src/settings/tileborder that read() gives and save(border) keeps. onBar is as tilelook.rows' source has it.
local function borderRows(read, save, onBar, plain)
  local over = rows.over(function(field)
    return read()[field]
  end, function(field, value)
    local border = read()
    if field == "width" then
      save(tileborder.new(border.colour, value, border.outside, border.rounded))
    elseif field == "outside" then
      save(tileborder.new(border.colour, border.width, value, border.rounded))
    else
      save(tileborder.shaped(border, value))
    end
  end)
  return {
    over.number("Border size", "width", tileborder.WIDTH),
    not plain and {
      rows.when(nil, not onBar, { over.pick("Placement", "outside", PLACEMENTS) }),
      over.pick("Corners", "rounded", CORNERS),
    },
  }
end

local function same(rgb)
  return rgb
end

local function borderRgb(border)
  return border.width > 0 and border.colour or CLEAR
end

-- border in rgb, in a line that shows even if it had none.
local function borderIn(rgb, border)
  return tileborder.new(rgb, math.max(1, border.width), border.outside, border.rounded)
end

-- How the row of each field reads and changes its value: rgbOf(value) gives the value's colour, with(rgb, value) the
-- same value in another colour, none is the value that draws nothing, and gear gives the rows for the rest of the
-- value, as borderRows does.
local FIELDS = {
  background = { rgbOf = same, with = same },
  border = { rgbOf = borderRgb, with = borderIn, none = tileborder.new(0, 0, false), gear = borderRows },
  alertBorder = {
    rgbOf = borderRgb,
    with = borderIn,
    none = alerts.OFF.alertBorder,
    gear = function(read, save)
      return borderRows(read, save, false, true)
    end,
  },
  alertFlash = {
    rgbOf = function(value)
      return alerts.rgb("alertFlash", value)
    end,
    with = same,
    none = alerts.OFF.alertFlash,
  },
}

-- A colour row for field of source, as tilelook.rows takes it.
local function colourRow(source, label, field)
  local def, follow = FIELDS[field], source.follow[field]
  local choices = util.flat({ follow or false, def.none and NONE or false, WHITE, style.COLOURS })
  -- What the icons have of their own, or nil while they follow what is above them.
  local function own()
    local value = source.get(field)
    return value ~= "default" and value or nil
  end
  local function read()
    return own() or source.above(field)
  end
  local function save(value, unsaved)
    if value == nil then
      value = source.unset
    end
    source.set(field, value, unsaved)
  end
  local function rgbOf(value)
    if follow and value == follow.id then
      return def.rgbOf(source.above(field))
    end
    local choice = style.find(choices, value)
    return choice and choice.rgb or value
  end
  return {
    kind = "colour",
    label = label,
    choices = choices,
    rgbOf = rgbOf,
    get = function()
      if follow and own() == nil then
        return follow.id
      end
      local rgb = def.rgbOf(read())
      for _, choice in ipairs(choices) do
        if choice.rgb == rgb then
          return choice.id
        end
      end
      return rgb
    end,
    set = function(value, unsaved)
      if follow and value == follow.id then
        save(nil, unsaved)
      elseif value == NONE.id then
        save(def.none, unsaved)
      else
        save(def.with(rgbOf(value), read()), unsaved)
      end
    end,
    -- One that follows makes the other follow too, or draw the same with nothing to follow.
    raw = {
      get = function()
        return { follows = follow ~= nil and own() == nil, value = read() }
      end,
      set = function(from)
        save(not (follow and from.follows) and from.value or nil)
      end,
    },
    gear = def.gear and function()
      return def.gear(read, save, source.onBar)
    end,
  }
end

-- The rows { background, border } for the icons source describes. A field is background, border, alertBorder or
-- alertFlash, and source is
--
-- get(field)                    the icons' own, or "default" or nil while they follow what is above them
-- above(field)                  what they follow
-- set(field, value, unsaved)    saves their own
-- unset                         what is saved for them to follow again, "default" for a bar and nil for an icon
-- follow                        by field, the choice that has them follow, { id, label }, nil with nothing to follow
-- onBar                         true for the icons of timer bars, whose borders are always inside
function tilelook.rows(source)
  return { colourRow(source, "Background", "background"), colourRow(source, "Border", "border") }
end

-- The rows { border, flash } for what marks source's icons missing or running out.
function tilelook.alerts(source)
  return { colourRow(source, "Expiring border", "alertBorder"), colourRow(source, "Expiring flash", "alertFlash") }
end

return tilelook
