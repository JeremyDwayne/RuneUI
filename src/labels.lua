-- One label's settings, their checks, and where, in what font and colour the label draws. A setting is { on,
-- place, x, y, size, colour }: place 1 to 9 across then down from the top left of its element, x and y a nudge in
-- pixels, size "hud" to follow the Style page's text size or points, and colour "hud" to follow the element's own
-- text colour, a COLOURS id or 0xRRGGBB. Pure.
local style = require("src/style")

local labels = {}

labels.PLACES = 9
labels.NUDGE = { min = -40, max = 40 }
labels.SIZE = { min = 10, max = 27 }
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

-- A setting from saved, a stored table or nil, with default's value for each field missing or malformed.
function labels.read(saved, default)
  saved = type(saved) == "table" and saved or {}
  local setting = {}
  for _, field in ipairs(labels.FIELDS) do
    local value = CHECKS[field](saved[field])
    if value == nil then
      value = default[field]
    end
    setting[field] = value
  end
  return setting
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

-- The font name a label in role draws in.
function labels.font(setting, look, role)
  if setting.size == "hud" then
    return look.fonts[role]
  end
  return style.font(look.family, "body", setting.size - style.ROLES.body)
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

-- text cut from its end to what fits w pixels at points, erring short.
function labels.fit(text, w, points)
  return text:sub(1, math.max(1, math.floor(w / (points * CHAR_W))))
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
