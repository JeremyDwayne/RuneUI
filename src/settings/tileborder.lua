-- The border round an icon: { colour, width, outside, rounded }, a src/lib/colour number, how many pixels wide it is,
-- whether it goes round the icon or inside it, where the icon shrinks to make room, and whether it has a dark line
-- outside its own and cut corners. Two borders alike are the same table, so == compares them, and none is ever changed.
-- Pure.
local fields = require("src/settings/fields")
local util = require("src/lib/util")

local tileborder = {}

tileborder.WIDTH = { min = 0, max = 8 }

local width = fields.strict(tileborder.WIDTH).check
-- The borders in use by a number made of their parts.
local made = setmetatable({}, { __mode = "v" })

function tileborder.new(colour, w, outside, rounded)
  local key = colour << 6 | w << 2 | (rounded and 2 or 0) | (outside and 1 or 0)
  local border = made[key]
  if border == nil then
    border = { colour = colour, width = w, outside = outside, rounded = rounded or false }
    made[key] = border
  end
  return border
end

-- What an icon has until the player picks another, by the shape the HUD's borders take.
tileborder.HUD = {
  rounded = tileborder.new(0xa6a6a6, 1, false, true),
  square = tileborder.new(0x000000, 1, false, false),
}
-- What a debuff's icon has until the player picks another. A debuff's border always has the dark line outside it.
tileborder.DEBUFF = tileborder.new(0xff8a1f, 1, false, false)

-- How wide border draws round an icon size pixels square, with the dark line of a rounded one, or of any for a debuff.
-- No border takes more than a quarter of its icon.
function tileborder.drawn(border, size, debuff)
  local line = (border.rounded or debuff) and border.width > 0 and 1 or 0
  return math.min(border.width + line, size // 4)
end

-- border rounded or square. One in the colour the HUD's has in its old shape takes the one it has in the new, as black
-- does not show in the dark line of a rounded one.
function tileborder.shaped(border, rounded)
  local from, to = tileborder.HUD[rounded and "square" or "rounded"], tileborder.HUD[rounded and "rounded" or "square"]
  local colour = border.colour == from.colour and to.colour or border.colour
  return tileborder.new(colour, border.width, border.outside, rounded)
end

-- A border from a stored or chosen value, or nil for one that is not a border. One saved before borders had a width is
-- its colour alone.
function tileborder.check(value)
  if fields.rgb(value) then
    return tileborder.new(value, 1, false)
  end
  value = util.tableOr(value)
  local colour, w = fields.rgb(value.colour), width(value.width)
  return colour and w and tileborder.new(colour, w, value.outside == true, value.rounded == true) or nil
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
