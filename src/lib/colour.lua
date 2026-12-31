-- A colour as a setting saves it and the HUD passes it on: 0xRRGGBB, with how see-through it is, from 0 to 100 percent,
-- in the byte above that, so an opaque colour is plain 0xRRGGBB. A colour that follows the combat style is the id
-- "style", or see-through that id with its opacity, such as "style@60". Also the sums on colours: typed ones, hue and
-- brightness, mixing, and which text stands out over which fill. Pure.
local colour = {}

local RGB = 0xFFFFFF
colour.STYLE = "style"
-- The largest number a colour can be: white, wholly see-through.
colour.MAX = 100 << 24 | RGB
-- The dark text Auto draws over a bright fill.
colour.DARK_TEXT = 0x111316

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

-- A typed "#RRGGBB" or "RRGGBB" as an opaque colour, or nil.
function colour.parseHex(text)
  local digits = type(text) == "string" and text:match("^%s*#?(%x%x%x%x%x%x)%s*$")
  return digits and tonumber(digits, 16)
end

function colour.formatHex(rgb)
  return string.format("#%06X", colour.plain(rgb))
end

local function channels(rgb)
  return (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF
end

-- Hue in degrees from 0 to 360, saturation and value from 0 to 1.
function colour.hsv(rgb)
  local r, g, b = channels(rgb)
  local max = math.max(r, g, b)
  local min = math.min(r, g, b)
  local d = max - min
  local h = 0
  if d > 0 then
    if max == r then
      h = ((g - b) / d) % 6
    elseif max == g then
      h = (b - r) / d + 2
    else
      h = (r - g) / d + 4
    end
  end
  return h * 60, max > 0 and d / max or 0, max / 255
end

-- The colour of a hue, saturation and value as colour.hsv gives them.
function colour.rgb(h, s, v)
  local function channel(n)
    local k = (n + h / 60) % 6
    return math.floor((v - v * s * math.max(0, math.min(k, 4 - k, 1))) * 255 + 0.5)
  end
  return (channel(5) << 16) | (channel(3) << 8) | channel(1)
end

-- rgb a quarter brighter, 255 at most in each channel, at rgb's opacity.
function colour.brighter(rgb)
  local r, g, b = channels(rgb)
  local function channel(from)
    return math.min(255, math.floor(from * 1.25 + 0.5))
  end
  return rgb >> 24 << 24 | channel(r) << 16 | channel(g) << 8 | channel(b)
end

-- rgb with share, 0 to 1, of into mixed in, at rgb's opacity.
function colour.mix(rgb, into, share)
  local r, g, b = channels(rgb)
  local r2, g2, b2 = channels(into)
  local function channel(from, to)
    return math.floor(lerp(from, to, share) + 0.5)
  end
  return rgb >> 24 << 24 | channel(r, r2) << 16 | channel(g, g2) << 8 | channel(b, b2)
end

-- What a sprite's channel at from is tinted with to come out at want, 255 at most.
local function tinted(want, from)
  return math.min(255, (want * 255 + from // 2) // math.max(1, from))
end

-- The tint that draws the parts of a sprite that are art, an rgb, as close to rgb as a tint can, which only darkens.
function colour.tint(rgb, art)
  local r, g, b = channels(rgb)
  local r2, g2, b2 = channels(art)
  return rgb >> 24 << 24 | tinted(r, r2) << 16 | tinted(g, g2) << 8 | tinted(b, b2)
end

-- rgb as light as a tint can get art in its hue.
local function within(rgb, art)
  local r, g, b = channels(rgb)
  local r2, g2, b2 = channels(art)
  local share = math.min(1, r2 / math.max(1, r), g2 / math.max(1, g), b2 / math.max(1, b))
  return colour.mix(rgb, 0x000000, 1 - share)
end

-- The tint that draws the parts of a sprite that are art in rgb's hue, darker than rgb where art is.
function colour.hueTint(rgb, art)
  return colour.tint(within(rgb, art), art)
end

-- What rgb looks like under a sprite that is art on average, drawn over it in that tint at percent.
function colour.under(rgb, art, percent)
  return colour.mix(rgb, within(rgb, art), percent / 100)
end

-- sRGB relative luminance above which a fill needs dark text.
local DARK_TEXT_LUMINANCE = 0.28

local function linear(c)
  c = c / 255
  return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
end

-- rgb's sRGB relative luminance.
function colour.luminance(rgb)
  local r, g, b = channels(rgb)
  return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
end

-- The contrast ratio of two colours, from 1 for alike to 21 for black and white.
function colour.contrast(a, b)
  a, b = colour.luminance(a), colour.luminance(b)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

-- Whether Auto draws dark text over a fill of rgb.
function colour.dark(rgb)
  return colour.luminance(rgb) > DARK_TEXT_LUMINANCE
end

-- Whether Auto draws text that runs over both a and b dark: when dark text's lower contrast of the two beats white's.
-- 0.05 is the light a contrast ratio adds to each side, and white's is 1.05.
function colour.darkAcross(a, b)
  return (colour.luminance(a) + 0.05) * (colour.luminance(b) + 0.05)
    > 1.05 * (colour.luminance(colour.DARK_TEXT) + 0.05)
end

return colour
