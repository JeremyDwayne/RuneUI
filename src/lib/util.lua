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

-- Moves the entry at from, nil for none, to place to in list, clamped to it. Returns whether it moved.
function util.move(list, from, to)
  to = from and util.whole(clamp(to, 1, #list))
  if from == nil or to == from then
    return false
  end
  table.insert(list, to, table.remove(list, from))
  return true
end

-- What list holds, in one new list: without its nil, false and empty entries, and with each list of tables among them
-- opened out.
function util.flat(list, out)
  out = out or {}
  local last = 0
  for i in pairs(list) do
    last = math.max(last, i)
  end
  for i = 1, last do
    local value = list[i] or {}
    local key = next(value)
    if type(key) == "number" then
      util.flat(value, out)
    elseif key ~= nil then
      out[#out + 1] = value
    end
  end
  return out
end

-- A copy of record, a table or nil, whose fields can be set without changing record's.
function util.copy(record)
  local out = {}
  for field, value in pairs(record or {}) do
    out[field] = value
  end
  return out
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

-- What a copy of something the player titled is called, in max characters.
function util.copyTitle(title, max)
  return util.title(title, max - 5) .. " copy"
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

-- A number that stands for name, a client name, in saved settings, so what it gives a name must never change. Two names
-- share one with a chance of 1 in 16 million. It stays below 2^24, as the game's save rounds larger numbers.
function util.hash(name)
  local n = 0
  for i = 1, #name do
    n = (n ~ name:byte(i)) * 0x01000193 & 0xFFFFFFFF
  end
  return (n ~ n >> 24) & 0xFFFFFF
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
