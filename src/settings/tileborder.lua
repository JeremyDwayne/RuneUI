-- The border round an icon: { colour, width, outside }, a src/lib/colour number, how many pixels wide it is and
-- whether it goes round the icon or inside it, where the icon shrinks to make room. Two borders alike are the same
-- table, so == compares them, and none is ever changed. Pure.
local fields = require("src/settings/fields")
local util = require("src/lib/util")

local tileborder = {}

tileborder.WIDTH = { min = 0, max = 8 }

local width = fields.strict(tileborder.WIDTH).check
-- The borders in use by a number made of their parts.
local made = setmetatable({}, { __mode = "v" })

function tileborder.new(colour, w, outside)
  local key = colour << 5 | w << 1 | (outside and 1 or 0)
  local border = made[key]
  if border == nil then
    border = { colour = colour, width = w, outside = outside }
    made[key] = border
  end
  return border
end

-- What every icon has until the player picks another.
tileborder.DEFAULT = tileborder.new(0x000000, 1, false)

-- A border from a stored or chosen value, or nil for one that is not a border. One saved before borders had a width is
-- its colour alone.
function tileborder.check(value)
  if fields.rgb(value) then
    return tileborder.new(value, 1, false)
  end
  value = util.tableOr(value)
  local colour, w = fields.rgb(value.colour), width(value.width)
  return colour and w and tileborder.new(colour, w, value.outside == true) or nil
end

-- A field that holds a border or follow, the id of what the icon takes in place of its own.
function tileborder.field(follow)
  return {
    default = follow,
    check = function(value)
      return value == follow and value or tileborder.check(value)
    end,
  }
end

-- A border's width and side in a few letters, such as "3 px out".
function tileborder.summary(border)
  if border.width == 0 then
    return "None"
  end
  return border.width .. (border.outside and " px out" or " px in")
end

return tileborder
