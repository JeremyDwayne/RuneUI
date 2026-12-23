-- What the colour popup needs to set the background and border of icons, for each page that does: those of every
-- cooldown bar, of one bar, of the ammo icon, of a buff row, and of a single icon. The border and flash that mark a
-- buff or debuff missing or running out are set the same way.
local alerts = require("src/settings/alerts")
local colour = require("src/lib/colour")
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")

local tilelook = {}

local WHITE = { id = "white", label = "White", rgb = 0xffffff }
local NONE = { id = "none", label = "None", rgb = colour.with(0, 0) }

local function same(value)
  return value
end

-- What source's icons have of their own for field, or nil.
local function ownOf(source, field)
  local held = source.get(field)
  return held ~= source.follow.id and held or nil
end

-- The src/ui/form colour row for field of source, as tilelook.rows takes it. choices follow its source.follow, and the
-- row's colour is colourOf(held) of what is held in field, and saved as holding(rgb), or off for None.
local function colourRow(source, label, field, choices, colourOf, holding, off)
  local function rgbOf(value)
    local choice = style.find(choices, value)
    return choice == nil and value or choice.rgb or colourOf(source.above(field))
  end
  return {
    kind = "colour",
    label = label,
    choices = choices,
    rgbOf = rgbOf,
    get = function()
      local held = ownOf(source, field)
      if held == nil then
        return source.follow.id
      end
      local rgb = colourOf(held)
      for _, choice in ipairs(choices) do
        if choice.rgb == rgb then
          return choice.id
        end
      end
      return rgb
    end,
    set = function(value, unsaved)
      local held = nil
      if value == NONE.id then
        held = off
      elseif value ~= source.follow.id then
        held = holding(rgbOf(value))
      end
      source.set(field, held, unsaved)
    end,
  }
end

-- The src/ui/form colour rows { background, border } for the icons source describes: follow, the { id, label } of
-- having none of their own, get(field), their own background or border, or follow's id or nil for none, above(field),
-- what they show then, and set(field, value, unsaved), which saves one, nil for none, or with unsaved only shows it.
function tilelook.rows(source)
  local choices = { source.follow, WHITE, table.unpack(style.COLOURS) }
  local function border()
    return ownOf(source, "border") or source.above("border")
  end
  local background = colourRow(source, "Background", "background", choices, same, same)
  local edge = colourRow(source, "Border", "border", choices, function(held)
    return held.colour
  end, function(rgb)
    local held = border()
    return tileborder.new(rgb, held.width, held.outside, held.rounded)
  end)
  edge.border = {
    get = border,
    set = function(value)
      source.set("border", value)
    end,
  }
  edge.summary = function()
    return ownOf(source, "border") and tileborder.summary(border()) or nil
  end
  return { background, edge }
end

-- The heading over tilelook.alerts' rows.
tilelook.ALERTS = { kind = "heading", label = "Missing or running out" }

-- The src/ui/form rows { border, flash } of the src/settings/alerts marks source holds, as tilelook.rows takes it, by
-- its alertBorder and alertFlash.
function tilelook.alerts(source)
  local choices = { source.follow, NONE, WHITE, table.unpack(style.COLOURS) }
  local function edge()
    return ownOf(source, "alertBorder") or source.above("alertBorder")
  end
  local rows = {}
  for i, label in ipairs({ "Border", "Flash" }) do
    local field = "alert" .. label
    rows[i] = colourRow(source, label, field, choices, function(held)
      return alerts.rgb(field, held)
    end, function(rgb)
      -- A colour picked while there is no border shows in one again.
      return i == 2 and rgb or tileborder.new(rgb, math.max(1, edge().width), false)
    end, alerts.OFF[field])
  end
  rows[1].border = {
    plain = true,
    get = edge,
    set = function(value)
      source.set("alertBorder", value)
    end,
  }
  return rows
end

-- tilelook.rows for icons of the Cooldown manager's that follow every bar's until set: get(field) and set(field, value,
-- unsaved) read and save theirs, "all" while they do.
function tilelook.barRows(saved, get, set)
  return tilelook.rows({
    follow = { id = "all", label = "All bars" },
    get = get,
    above = function(field)
      return savedgroups.tile({ [field] = "all" }, saved.tileColours(), field, saved.appearance().hudBorder)
    end,
    set = function(field, value, unsaved)
      set(field, value or "all", unsaved)
    end,
  })
end

-- The colour of a border as one pixel round a small picture shows it, dark for a border with no width.
function tilelook.edge(border)
  return border.width > 0 and colour.plain(border.colour) or 0x000000
end

return tilelook
