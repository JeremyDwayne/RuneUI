-- The border of an icon, a frame, a bar or the damage meter: { colour, width, outside, rounded }, a src/lib/colour
-- number, how many pixels wide it is, whether it goes round an icon or inside it, where what it holds shrinks to make
-- room, and whether it has a dark line outside its own and cut corners. Two borders alike are the same table, so ==
-- compares them, and none is ever changed. Pure.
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

-- What the HUD's borders are in each shape until the player picks another colour or width.
tileborder.HUD = {
  rounded = tileborder.new(0xa6a6a6, 1, false, true),
  square = tileborder.new(0x000000, 1, false, false),
}
-- The HUD's square border inside a src/settings/outerborder, whose id is its outer.
tileborder.OUTER = {}
for _, outer in ipairs({ "window", "gilded", "stone", "silver" }) do
  tileborder.OUTER[outer] = { colour = 0x000000, width = 1, outside = false, rounded = false, outer = outer }
end
-- What a debuff's icon has until the player picks another. A debuff's border always has the dark line outside it.
tileborder.DEBUFF = tileborder.new(0xff8a1f, 1, false, false)
-- What the damage meter has until the player picks another.
tileborder.METER = tileborder.new(0x5c6570, 1, false, false)
-- One that draws nothing.
tileborder.NONE = tileborder.new(0x000000, 0, false, false)
-- A border saved before one had a colour and a width, by the word it was saved as.
local WORDS = {
  rounded = tileborder.HUD.rounded,
  square = tileborder.HUD.square,
  none = tileborder.NONE,
}

-- How wide border draws in a box whose shorter side is size pixels, with the dark line of a rounded one, or of any for
-- a debuff. No border takes more than a quarter of its box, unless size is nil, for a box that grows with its border.
function tileborder.drawn(border, size, debuff)
  local line = (border.rounded or debuff) and border.width > 0 and 1 or 0
  local whole = border.width + line
  return size and math.min(whole, size // 4) or whole
end

-- border rounded or square. One in the colour the HUD's has in its old shape takes the one it has in the new, as black
-- does not show in the dark line of a rounded one.
function tileborder.shaped(border, rounded)
  local from, to = tileborder.HUD[rounded and "square" or "rounded"], tileborder.HUD[rounded and "rounded" or "square"]
  local colour = border.colour == from.colour and to.colour or border.colour
  return tileborder.new(colour, border.width, border.outside, rounded)
end

-- A border from a stored or chosen value, or nil for one that is not a border. An icon's saved before borders had a
-- width is its colour alone.
function tileborder.check(value)
  if fields.rgb(value) then
    return tileborder.new(value, 1, false)
  elseif WORDS[value] ~= nil then
    return WORDS[value]
  end
  value = util.tableOr(value)
  if tileborder.OUTER[value.outer] ~= nil then
    return tileborder.OUTER[value.outer]
  end
  local colour, w = fields.rgb(value.colour), width(value.width)
  return colour and w and tileborder.new(colour, w, value.outside == true, value.rounded == true) or nil
end

-- A field that holds a border and starts as default: a border, or the id of what the part takes in place of its own.
-- game says that it can also hold "game", for the game's own frame.
function tileborder.field(default, game)
  return {
    default = default,
    check = function(value)
      return (value == default or game and value == "game") and value or tileborder.check(value)
    end,
  }
end

return tileborder
