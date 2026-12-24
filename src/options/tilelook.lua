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
-- src/settings/tileborder that held() gives and save(border) keeps.
local function borderRows(held, save, plain)
  local over = rows.over(function(field)
    return held()[field]
  end, function(field, value)
    local border = held()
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
    not plain and { over.pick("Placement", "outside", PLACEMENTS), over.pick("Corners", "rounded", CORNERS) },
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

-- What each field holds: rgbOf(held) is its colour, with(rgb, held) what holds that colour in place of held, none what
-- draws nothing, and gear(held, save) the rows for the rest of it.
local HOLDS = {
  background = { rgbOf = same, with = same },
  border = { rgbOf = borderRgb, with = borderIn, none = tileborder.new(0, 0, false), gear = borderRows },
  alertBorder = {
    rgbOf = borderRgb,
    with = borderIn,
    none = alerts.OFF.alertBorder,
    gear = function(held, save)
      return borderRows(held, save, true)
    end,
  },
  alertFlash = {
    rgbOf = function(held)
      return alerts.rgb("alertFlash", held)
    end,
    with = same,
    none = alerts.OFF.alertFlash,
  },
}

-- A colour row for field of source, as tilelook.rows takes it.
local function colourRow(source, label, field)
  local holds, follow = HOLDS[field], source.follow[field]
  local choices = util.flat({ follow or false, holds.none and NONE or false, WHITE, style.COLOURS })
  -- What the icons have of their own, or nil while they follow what is above them.
  local function own()
    local value = source.get(field)
    return value ~= "default" and value or nil
  end
  local function held()
    return own() or source.above(field)
  end
  local function save(value, unsaved)
    source.set(field, value, unsaved)
  end
  local function rgbOf(value)
    if follow and value == follow.id then
      return holds.rgbOf(source.above(field))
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
      local rgb = holds.rgbOf(held())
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
        save(holds.none, unsaved)
      else
        save(holds.with(rgbOf(value), held()), unsaved)
      end
    end,
    raw = { get = own, set = save },
    gear = holds.gear and function()
      return holds.gear(held, save)
    end,
  }
end

-- The rows { background, border } for the icons source describes. get(field) gives their own background, border,
-- alertBorder or alertFlash, "default" or nil while they follow what is above them, which above(field) gives.
-- set(field, value, unsaved) saves their own, nil to follow again. follow has the choice of following for each field,
-- { id, label }, or nil for a field that starts with None.
function tilelook.rows(source)
  return { colourRow(source, "Background", "background"), colourRow(source, "Border", "border") }
end

-- The rows { border, flash } for what marks source's icons missing or running out.
function tilelook.alerts(source)
  return { colourRow(source, "Expiring border", "alertBorder"), colourRow(source, "Expiring flash", "alertFlash") }
end

return tilelook
