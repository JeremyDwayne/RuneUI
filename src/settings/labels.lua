-- One label's settings, their checks, and where, in what font and colour the label draws. A setting is { on, place,
-- outside, align, x, y, size, colour }: place 1 to 9 across then down from the top left of its element, outside to sit
-- off that side of an icon and not on it, align which edge of the icon one above or below it lines up with, x and y a
-- nudge in pixels, size "hud" to follow Global settings' text size or points, and colour "hud" to follow the element's
-- own text colour, a COLOURS id or 0xRRGGBB. Only what draws icons takes outside and align. Pure.
local fields = require("src/settings/fields")
local style = require("src/settings/style")
local util = require("src/lib/util")

local labels = {}

labels.NUDGE = { min = -40, max = 40 }
labels.SIZE = { min = 9, max = 27 }
labels.ALIGNS =
  { { id = "left", label = "Left" }, { id = "center", label = "Centre" }, { id = "right", label = "Right" } }
-- The width of an outside label's box, which holds any name, and its gap from the icon.
local OUTSIDE_W = 400
local OUTSIDE_GAP = 2
-- The client's one font below 10 pt, which every family takes at size 9.
local SMALLEST = { size = 9, font = "NOTOSANS_9" }
-- The colours a label offers before a custom one.
labels.COLOURS = {
  style.OWN_FONTS[1],
  style.find(style.TEXT_COLOURS, "white"),
  style.find(style.TEXT_COLOURS, "yellow"),
}

local FONT_SIZE = fields.number(labels.SIZE)
local SCHEMA = {
  on = fields.bool(),
  place = fields.number({ min = 1, max = 9 }),
  outside = fields.bool(),
  align = fields.option(labels.ALIGNS),
  x = fields.number(labels.NUDGE),
  y = fields.number(labels.NUDGE),
  size = {
    check = function(value)
      return value == "hud" and value or FONT_SIZE.check(value)
    end,
  },
  colour = fields.colour(labels.COLOURS),
}

-- value as field holds it, or nil when it is not one.
function labels.check(field, value)
  return SCHEMA[field] and SCHEMA[field].check(value)
end

-- One setting from saved, a stored table or nil, with the default's value for each field missing or malformed.
function labels.setting(saved, default)
  return fields.read(SCHEMA, saved, default)
end

-- An element's settings by label id, one for each of defaults, from saved, a stored table or nil.
function labels.read(saved, defaults)
  saved = util.tableOr(saved)
  local settings = {}
  for id, default in pairs(defaults) do
    settings[id] = labels.setting(saved[id], default)
  end
  return settings
end

-- What setting changes of default, for saving, or nil with nothing.
function labels.changes(setting, default)
  return fields.saving(SCHEMA, setting, default)
end

-- A copy of record, an element's saved settings, for saving, its labels, settings by id, holding only the fields that
-- differ from defaults, the default settings by id, so a profile string stays short. labels.read takes them back.
-- With none differing the copy holds no labels.
function labels.saving(record, defaults)
  local out = util.copy(record)
  out.labels = nil
  for id, setting in pairs(record.labels) do
    local own = labels.changes(setting, defaults[id])
    if own ~= nil then
      out.labels = out.labels or {}
      out.labels[id] = own
    end
  end
  return out
end

-- A copy of setting with field set to value, as one icon takes in place of its bar's or row's.
function labels.with(setting, field, value)
  local own = util.copy(setting)
  own[field] = value
  return own
end

-- Whether two settings hold the same values.
function labels.same(a, b)
  return fields.same(SCHEMA, a, b)
end

-- The points a label in role draws at in look, a src/settings/style look.
function labels.points(setting, look, role)
  if setting.size == "hud" then
    return style.ROLES[role] + look.step
  end
  return setting.size
end

-- The font name a label with a size of its own draws in at size points, from family.
function labels.fontAt(family, size)
  return size <= SMALLEST.size and SMALLEST.font or style.font(family, "body", size - style.ROLES.body)
end

-- The font name a label in role draws in, from family, the look's when nil.
function labels.font(setting, look, role, family)
  family = family or look.family
  if setting.size == "hud" then
    return family == look.family and look.fonts[role] or style.font(family, role, look.step)
  end
  return labels.fontAt(family, setting.size)
end

-- The share of an icon's size a time drawn large on it takes: alone, over a count along the bottom, and at three
-- characters or more, such as "12m".
local TIME_SHARES = { alone = 0.5, counted = 0.41, long = 0.36 }

-- The points a time drawn large on a size pixel icon takes in look, by its TIME_SHARES id, "alone" when nil. They
-- follow the icon until the time's setting gives a size.
function labels.timePoints(setting, look, size, share)
  return setting.size == "hud" and math.floor(size * TIME_SHARES[share or "alone"]) + look.step or setting.size
end

-- The font name, then the points, of a time on a size pixel icon under each TIME_SHARES id.
function labels.timeFonts(setting, look, size)
  local fonts, points = {}, {}
  for share in pairs(TIME_SHARES) do
    local own = labels.timePoints(setting, look, size, share)
    points[share] = own
    fonts[share] = labels.fontAt(look.family, own)
  end
  return fonts, points
end

-- The TIME_SHARES id of a time reading text, over a count when counted.
function labels.timeShare(text, counted)
  return #text > 2 and "long" or counted and "counted" or "alone"
end

-- A capital's height as a share of its text size, and the pixels an icon's edge and two outlines take between texts.
local CAP_H = 0.75
local TEXT_GAP = 6

-- How far down a time in a size pixel icon's middle row moves, up when below 0, so that it clears another label in
-- the top or bottom row, which sits near pixels in from its edge, and leaves far pixels at the edge across from it.
-- time and other are each { place, points, outside }, and one outside the icon is clear of the other already.
function labels.clearance(time, other, size, near, far)
  local row = (other.place - 1) // 3
  if time.outside or other.outside or (time.place - 1) // 3 ~= 1 or row == 1 then
    return 0
  end
  local half = time.points * CAP_H / 2
  local band = other.points * CAP_H + TEXT_GAP + near
  local room = math.floor(size / 2 - half - 1) - far
  local shift = math.max(0, math.min(math.ceil(band + half - size / 2), room))
  return row == 0 and shift or -shift
end

-- The rgb of a label's colour setting, or nil for "hud", which follows its element's text colour.
function labels.rgb(colour)
  if type(colour) == "number" then
    return colour
  end
  local choice = style.find(labels.COLOURS, colour)
  return choice and choice.rgb
end

-- A character's width as a share of its text size, as the party grid estimates it, since the client does not
-- measure text.
local CHAR_W = 0.7

-- The width text takes at points, as the client does not measure it, erring wide.
function labels.width(text, points)
  return math.ceil(#text * points * CHAR_W)
end

-- Each character's width in a number such as "12.2K | 78%" as a share of its text size in Verdana, a digit's for the
-- rest, and how wide the other font families run beside it.
local NUMBER =
  { [" "] = 0.35, [","] = 0.36, ["."] = 0.36, ["%"] = 1.27, K = 0.77, M = 0.95, ["|"] = 0.54, ["/"] = 0.69 }
local DIGIT = 0.71
local OTHER_FAMILY = 0.85

-- The width a number, or two with a sign between, takes at points in a style.FAMILIES font.
function labels.numberWidth(text, points, family)
  local w = 0
  for c in text:gmatch(".") do
    w = w + (NUMBER[c] or DIGIT)
  end
  return math.ceil(w * points * (family == "verdana" and 1 or OTHER_FAMILY))
end

-- How wide the byte c of a name draws, as a share of its text size in the widest HUD font, by the kind it is. The bytes
-- after a letter's first draw nothing.
local function byteWidth(c)
  if c:find("[fijlrtI%s%-,.:']") then
    return 0.42
  elseif c:find("[mwMW]") then
    return 1.05
  elseif c:find("%u") then
    return 0.78
  end
  return c:find("[^\x80-\xBF]") and 0.66 or 0
end

-- The options window's font beside the widest HUD font, by which its text is never measured short.
local WINDOW_FAMILY = 0.9

-- The width text takes in the options window's font at points, one of src/ui/draw's POINTS.
function labels.windowWidth(text, points)
  local w = 0
  for c in text:gmatch(".") do
    w = w + byteWidth(c)
  end
  return math.ceil(w * points * WINDOW_FAMILY)
end

-- As much of name as fits w pixels at points, no shorter than one character, by each character's own width, so a name
-- with room is never cut.
function labels.cut(name, w, points)
  local room = w / points
  for i = 1, #name do
    room = room - byteWidth(name:sub(i, i))
    if room < 0 and i > 1 then
      return (name:sub(1, i - 1):gsub("[\xC2-\xF4]$", ""))
    end
  end
  return name
end

-- As much of text as fits w pixels of the options window's font at points, with dots for the rest.
function labels.windowCut(text, w, points)
  if labels.windowWidth(text, points) <= w then
    return text
  end
  return labels.cut(text, w - labels.windowWidth("..", points), points * WINDOW_FAMILY) .. ".."
end

-- "Ek-ZekKil" -> "EZK", "Fractured Staff of Armadyl" -> "FSoA": the first letter of each part of a name split at
-- spaces, hyphens and inner capitals, in its own case. Nil for a name of one part.
local function initials(name)
  local out = {}
  for part in name:gsub("(%l)(%u)", "%1 %2"):gmatch("[^%s%-]+") do
    out[#out + 1] = part:match("%w")
  end
  return #out > 1 and table.concat(out) or nil
end

-- text as it fits w pixels at points, erring short: whole when it fits, else its initials, and cut from the end
-- when those still do not fit.
function labels.fit(text, w, points)
  local fits = math.max(1, math.floor(w / (points * CHAR_W)))
  if #text <= fits then
    return text
  end
  local short = initials(text)
  return short and short:sub(1, fits) or labels.cut(text, w, points)
end

-- Whether a label at place, 1 to 9, sits along edge, "top", "bottom", "left" or "right".
function labels.onEdge(place, edge)
  if edge == "top" or edge == "bottom" then
    return (place - 1) // 3 == (edge == "top" and 0 or 2)
  end
  return (place - 1) % 3 == (edge == "left" and 0 or 2)
end

-- How far across and down a label at place moves to sit lift further in from edge, 0 and 0 for one not along it.
function labels.inward(place, edge, lift)
  if lift == 0 or not labels.onEdge(place, edge) then
    return 0, 0
  end
  return edge == "left" and lift or edge == "right" and -lift or 0,
    edge == "top" and lift or edge == "bottom" and -lift or 0
end

-- Where a label draws in the box bx, by, bw, bh, as x, y, w, h and the column it aligns to, 0 left, 1 centre and 2
-- right. spot, the label's { w, h, padX, padY }, is its box at Global settings' text size and how far it sits in from
-- the sides, though one in the middle column spans the width and one in the middle row the height. lift moves one
-- along edge further in, as labels.inward does. grow, the points the label is above that text size, widens it to the
-- element and makes it as much taller.
function labels.place(setting, spot, bx, by, bw, bh, lift, grow, edge)
  local column = (setting.place - 1) % 3
  local row = (setting.place - 1) // 3
  local w, h = spot.w, spot.h
  if grow ~= 0 then
    w, h = math.max(w, bw - 2 * spot.padX), h + math.max(0, grow)
  end
  local x, y = bx + spot.padX, by + spot.padY
  if column == 1 then
    x, w = bx, bw
  elseif column == 2 then
    x = bx + bw - spot.padX - w
  end
  if row == 1 then
    y, h = by, bh
  elseif row == 2 then
    y = by + bh - spot.padY - h
  end
  local dx, dy = labels.inward(setting.place, edge, lift)
  return x + dx + setting.x, y + dy + setting.y, w, h, column
end

-- The place a label shows at: its own, or for one outside its icon whose place is the middle, below the icon.
function labels.shownPlace(setting)
  return setting.outside and setting.place == 5 and 8 or setting.place
end

-- Whether a label's align moves it, as it does one above or below its icon.
function labels.aligns(setting)
  return setting.outside and labels.shownPlace(setting) % 3 == 2
end

-- Where a label h tall draws outside the box bx, by, bw, bh, as labels.place returns it: above or below it, lined up
-- by its align, or else beside it, level with its top, middle or bottom.
function labels.outside(setting, h, bx, by, bw, bh)
  local place, w = labels.shownPlace(setting), OUTSIDE_W
  local side, row = (place - 1) % 3, (place - 1) // 3
  local x, y, column
  if side == 1 then
    for i, align in ipairs(labels.ALIGNS) do
      column = align.id == setting.align and i - 1 or column
    end
    x, y = bx + (bw - w) * column // 2, row == 0 and by - OUTSIDE_GAP - h or by + bh + OUTSIDE_GAP
  else
    column = 2 - side
    x, y = side == 0 and bx - OUTSIDE_GAP - w or bx + bw + OUTSIDE_GAP, by + (bh - h) * row // 2
  end
  return x + setting.x, y + setting.y, w, h, column
end

-- The smallest icon a labels.strip leaves, and what a label's box takes over its points with the gap from its icon.
local STRIP_ICON, STRIP_PAD = 24, 4 + OUTSIDE_GAP

-- How an icon size pixels square goes in a strip h tall with every label it draws in view, for a preview. drawn lists
-- { setting, points } of each. Returns the icon's size there, and the pixels to keep above it and below it.
function labels.strip(drawn, size, h)
  local above, below = 0, 0
  for _, label in ipairs(drawn) do
    local setting = label.setting
    local place = setting.on and setting.outside and labels.shownPlace(setting)
    if place == 2 then
      above = math.max(above, label.points + STRIP_PAD - setting.y)
    elseif place == 8 then
      below = math.max(below, label.points + STRIP_PAD + setting.y)
    end
  end
  return math.min(size, math.max(STRIP_ICON, h - above - below)), above, below
end

return labels
