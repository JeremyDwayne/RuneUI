-- One label's settings, their checks, and where, in what font and colour the label draws. A setting is { on,
-- place, x, y, size, colour }: place 1 to 9 across then down from the top left of its element, x and y a nudge in
-- pixels, size "hud" to follow the Style page's text size or points, and colour "hud" to follow the element's own
-- text colour, a COLOURS id or 0xRRGGBB. Pure.
local style = require("src/style")
local util = require("src/util")

local labels = {}

labels.PLACES = 9
labels.NUDGE = { min = -40, max = 40 }
labels.SIZE = { min = 9, max = 27 }
-- The client's one font below 10 pt, which every family takes at size 9.
local SMALLEST = { size = 9, font = "NOTOSANS_9" }
-- The colours a label offers before a custom one.
labels.COLOURS = {
  { id = "hud", label = "Match HUD" },
  style.find(style.TEXT_COLOURS, "white"),
  style.find(style.TEXT_COLOURS, "yellow"),
}

local function inRange(value, limits)
  return type(value) == "number" and math.floor(clamp(value, limits.min, limits.max) + 0.5) or nil
end

-- Each field's check, taking a stored or chosen value and returning it as a setting holds it, or nil.
local CHECKS = {
  on = function(value)
    if type(value) == "boolean" then
      return value
    end
  end,
  place = function(value)
    return inRange(value, { min = 1, max = labels.PLACES })
  end,
  x = function(value)
    return inRange(value, labels.NUDGE)
  end,
  y = function(value)
    return inRange(value, labels.NUDGE)
  end,
  size = function(value)
    return value == "hud" and value or inRange(value, labels.SIZE)
  end,
  colour = function(value)
    if type(value) == "number" then
      local rgb = math.tointeger(value)
      return rgb and rgb >= 0 and rgb <= 0xFFFFFF and rgb or nil
    end
    return style.find(labels.COLOURS, value) and value or nil
  end,
}
labels.FIELDS = { "on", "place", "x", "y", "size", "colour" }

-- value as field holds it, or nil when it is not one.
function labels.check(field, value)
  local check = CHECKS[field]
  return check and check(value)
end

-- An element's settings by label id, one for each of defaults, from saved, a stored table or nil, with the default's
-- value for each field missing or malformed.
function labels.read(saved, defaults)
  saved = util.tableOr(saved)
  local settings = {}
  for id, default in pairs(defaults) do
    local own, setting = util.tableOr(saved[id]), {}
    for _, field in ipairs(labels.FIELDS) do
      local value = CHECKS[field](own[field])
      if value == nil then
        value = default[field]
      end
      setting[field] = value
    end
    settings[id] = setting
  end
  return settings
end

-- A copy of record, an element's saved settings, for saving, its labels, settings by id, holding only the fields that
-- differ from defaults, the default settings by id, so a profile string stays short. labels.read takes them back. With
-- none differing the copy holds no labels.
function labels.saving(record, defaults)
  local out = {}
  for field, value in pairs(record) do
    out[field] = value
  end
  out.labels = nil
  for id, setting in pairs(record.labels) do
    for _, field in ipairs(labels.FIELDS) do
      if setting[field] ~= defaults[id][field] then
        out.labels = out.labels or {}
        out.labels[id] = out.labels[id] or {}
        out.labels[id][field] = setting[field]
      end
    end
  end
  return out
end

-- Whether two settings hold the same values.
function labels.same(a, b)
  for _, field in ipairs(labels.FIELDS) do
    if a[field] ~= b[field] then
      return false
    end
  end
  return true
end

-- The points a label in role draws at in look, a src/style look.
function labels.points(setting, look, role)
  if setting.size == "hud" then
    return style.ROLES[role] + look.step
  end
  return setting.size
end

-- The font name a label in role draws in, from family, the look's when nil.
function labels.font(setting, look, role, family)
  family = family or look.family
  if setting.size == "hud" then
    return family == look.family and look.fonts[role] or style.font(family, role, look.step)
  end
  if setting.size <= SMALLEST.size then
    return SMALLEST.font
  end
  return style.font(family, "body", setting.size - style.ROLES.body)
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
    fonts[share] = own <= SMALLEST.size and SMALLEST.font or style.font(look.family, "body", own - style.ROLES.body)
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

-- How far down a time in a size pixel icon's middle row moves, up when below 0, so that it clears another label in the
-- top or bottom row, which clears lift pixels of the bottom. time and other are each { place, points }.
function labels.clearance(time, other, size, lift)
  local row = (other.place - 1) // 3
  if (time.place - 1) // 3 ~= 1 or row == 1 then
    return 0
  end
  local half = time.points * CAP_H / 2
  local band = other.points * CAP_H + TEXT_GAP + (row == 2 and lift or 0)
  local shift = math.max(0, math.min(math.ceil(band + half - size / 2), math.floor(size / 2 - half - 1)))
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

-- A character's width as a share of its text size in the bold HUD fonts, by the kind it is.
local NARROW, WIDE, CAPITAL, OTHER = 0.42, 1.05, 0.78, 0.66

-- As much of name as fits w pixels at points, no shorter than one character, by each character's own width, so a name
-- with room is never cut.
function labels.cut(name, w, points)
  local room = w / points
  for i = 1, #name do
    local c = name:sub(i, i)
    if c:find("[fijlrtI%s%-]") then
      room = room - NARROW
    elseif c:find("[mwMW]") then
      room = room - WIDE
    elseif c:find("%u") then
      room = room - CAPITAL
    elseif c:find("[^\x80-\xBF]") then
      room = room - OTHER
    end
    if room < 0 and i > 1 then
      return (name:sub(1, i - 1):gsub("[\xC2-\xF4]$", ""))
    end
  end
  return name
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
  return (initials(text) or text):sub(1, fits)
end

-- Where a label draws in the box bx, by, bw, bh, as x, y, w, h and the column it aligns to, 0 left, 1 centre and 2
-- right. A label in the middle column spans the box's width and one in the middle row its height. Elsewhere spot,
-- the label's { w, h, padX, padY }, gives its box at the Style page's size and how far it sits in from the
-- element's sides. lift raises the bottom row further, as over a bar along the element's bottom. grow is how many
-- points the label is above the Style page's size, which widens its box to the element's and makes it that much
-- taller, never shorter. The text is centred down its box.
function labels.place(setting, spot, bx, by, bw, bh, lift, grow)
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
    y = by + bh - spot.padY - lift - h
  end
  return x + setting.x, y + setting.y, w, h, column
end

return labels
