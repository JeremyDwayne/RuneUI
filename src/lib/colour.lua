-- A colour as a setting saves it and the HUD passes it on: 0xRRGGBB, with how see-through it is, from 0 to 100 percent,
-- in the byte above that, so an opaque colour is plain 0xRRGGBB. A colour that follows the combat style is the id
-- "style", or see-through that id with its opacity, such as "style@60". Pure.
local colour = {}

local RGB = 0xFFFFFF
colour.STYLE = "style"
-- The largest number a colour can be: white, wholly see-through.
colour.MAX = 100 << 24 | RGB

-- The opacity of rgb, a colour's number, in percent.
function colour.opacity(rgb)
  return 100 - (rgb >> 24)
end

-- rgb with nothing see-through.
function colour.plain(rgb)
  return rgb & RGB
end

-- value, a colour's number or an id, at opacity percent.
function colour.with(value, opacity)
  if type(value) == "number" then
    return (100 - opacity) << 24 | value & RGB
  end
  return opacity < 100 and value .. "@" .. opacity or value
end

-- The id of value, a saved colour, and its opacity, or value as it is and 100 when it is no see-through "style".
function colour.split(value)
  local opacity = type(value) == "string" and value:match("^" .. colour.STYLE .. "@(%d+)$")
  if opacity then
    return colour.STYLE, math.min(100, math.tointeger(tonumber(opacity)) or 100)
  end
  return value, 100
end

return colour
