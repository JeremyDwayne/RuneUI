-- Small helpers on plain Lua values, shared by the pure modules and the pages.
local util = {}

-- Seconds in a server tick.
util.TICK = 0.6

-- The index of value in list, or nil.
function util.indexOf(list, value)
  for i, v in ipairs(list) do
    if v == value then
      return i
    end
  end
end

-- n as an integer when it is a whole number, since PersistentDB hands every number back as a float.
function util.whole(n)
  return math.tointeger(n) or n
end

-- The whole seconds to show of left, since seconds after it was read, rounded up so it reads 1 until none are left.
function util.secondsLeft(left, since)
  return math.max(1, math.ceil(left - since - 1e-6))
end

-- value when it is a table, such as one read from the store, or a new one.
function util.tableOr(value)
  return type(value) == "table" and value or {}
end

-- A name the player typed, cut to max characters without surrounding spaces, control characters or the < and > the
-- game reads as markup, or nil when nothing is left.
function util.title(value, max)
  if type(value) ~= "string" then
    return nil
  end
  local name = value:gsub("[%c<>]", ""):match("^%s*(.*)$"):sub(1, max):match("^(.-)%s*$")
  return name ~= "" and name or nil
end

-- line cut at a word to fit chars, ending "..." when cut.
function util.cut(line, chars)
  if #line <= chars then
    return line
  end
  return line:sub(1, chars - 3):gsub("[%s,]+%S*$", "") .. "..."
end

-- A client name of one word, such as ATTACK, as "Attack".
function util.sentence(word)
  return word:sub(1, 1) .. word:sub(2):lower()
end

-- The game's text without its markup: "Basic<nbsp>Attack" as "Basic Attack". An input field draws a tag as typed, and
-- a tag's letters would count toward a name's width.
function util.plain(text)
  return (text:gsub("<nbsp>", " "):gsub("<[^>]*>", ""))
end

-- The first paragraph of a description, without tags or surrounding quotes.
function util.firstLine(info)
  local line = util.plain(info:match("^(.-)<br>") or info)
  return line:match('^[%s"]*(.-)[%s";]*$')
end

return util
