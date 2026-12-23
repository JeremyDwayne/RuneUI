-- What the colour popup needs to set the background and border of icons, for each page that does: those of every
-- cooldown bar, of one bar, of the ammo icon, of a buff row, and of a single icon.
local colour = require("src/lib/colour")
local savedgroups = require("src/settings/savedgroups")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")

local tilelook = {}

local WHITE = { id = "white", label = "White", rgb = 0xffffff }

-- The src/ui/form colour rows { background, border } for the icons source describes: follow, the { id, label } of
-- having none of their own, get(field), their own background or border, or an id or nil for none, above(field), what
-- they show then, and set(field, value, unsaved), which saves one, nil for none, or with unsaved only shows it.
function tilelook.rows(source)
  local choices = { source.follow, WHITE, table.unpack(style.COLOURS) }

  -- The background or border the icons have of their own, or nil.
  local function own(field)
    local held = source.get(field)
    return type(held) ~= "string" and held or nil
  end
  local function border()
    return own("border") or source.above("border")
  end

  -- The row for field, whose colour is colourOf(held) of what is held in it, and saved as holding(rgb).
  local function row(label, field, colourOf, holding)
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
        local held = own(field)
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
        source.set(field, value ~= source.follow.id and holding(rgbOf(value)) or nil, unsaved)
      end,
    }
  end

  local background = row("Background", "background", function(rgb)
    return rgb
  end, function(rgb)
    return rgb
  end)
  local edge = row("Border", "border", function(held)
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
    return own("border") and tileborder.summary(border()) or nil
  end
  return { background, edge }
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
