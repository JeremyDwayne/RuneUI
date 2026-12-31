-- How wide text draws, guessed from its characters as the client does not measure text, and text cut to the room it
-- has. The guesses err wide. Pure.
local textfit = {}

-- A character's width as a share of its text size, since the client does not measure text.
local CHAR_W = 0.7

-- The width text takes at points, as the client does not measure it, erring wide.
function textfit.width(text, points)
  return math.ceil(#text * points * CHAR_W)
end

-- Each character's width in a number such as "12.2K | 78%" as a share of its text size in Verdana, a digit's for the
-- rest, and how wide the other font families run beside it.
local NUMBER =
  { [" "] = 0.35, [","] = 0.36, ["."] = 0.36, ["%"] = 1.27, K = 0.77, M = 0.95, ["|"] = 0.54, ["/"] = 0.69 }
local DIGIT = 0.71
local OTHER_FAMILY = 0.85

-- The width a number, or two with a sign between, takes at points in a style.FAMILIES font.
function textfit.numberWidth(text, points, family)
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
-- The same for the HUD fonts narrower than the widest, by how their names start.
local NARROWER = { NOTOSANS = WINDOW_FAMILY, MUSEO = WINDOW_FAMILY }

-- The width text takes in the options window's font at points, one of src/ui/draw's POINTS.
function textfit.windowWidth(text, points)
  local w = 0
  for c in text:gmatch(".") do
    w = w + byteWidth(c)
  end
  return math.ceil(w * points * WINDOW_FAMILY)
end

-- As much of name as fits w pixels at points, no shorter than one character, by each character's own width, so a name
-- with room is never cut.
function textfit.cut(name, w, points)
  local room = w / points
  for i = 1, #name do
    room = room - byteWidth(name:sub(i, i))
    if room < 0 and i > 1 then
      return (name:sub(1, i - 1):gsub("[\xC2-\xF4]$", ""))
    end
  end
  return name
end

-- cut for a name in the client's font of that name.
function textfit.cutIn(font, name, w, points)
  return textfit.cut(name, w, points * (NARROWER[font:match("^%u+")] or 1))
end

-- As much of text as fits w pixels at points, with dots for the rest.
function textfit.shorten(text, w, points)
  local dots = ".."
  if textfit.cut(text, w, points) == text then
    return text
  end
  return (textfit.cut(text, w - #dots * byteWidth(".") * points, points):gsub("%s+$", "")) .. dots
end

-- shorten for the options window's font.
function textfit.windowCut(text, w, points)
  return textfit.shorten(text, w, points * WINDOW_FAMILY)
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

-- text as it fits an icon w pixels wide at points: whole when it fits, else its initials, and cut from the end when
-- those still do not fit.
function textfit.fit(text, w, points)
  if textfit.cut(text, w, points) == text then
    return text
  end
  return textfit.cut(initials(text) or text, w, points)
end

return textfit
