-- The text a profile is shared as: "RuneUI:3:" then its name and saved tables as src/lib/squeeze packs them, so that a
-- profile with thousands of changes fits in the game's text field. src/settings/profiles writes it on Export and reads
-- it on Import. Pure. The readers are RuneUI's own, so a pasted string is only ever data: tables, strings, numbers and
-- booleans, with its length, nesting and numbers capped.
local squeeze = require("src/lib/squeeze")
local util = require("src/lib/util")

local profilestring = {}

-- The longest string written and read, the game's text field's limit.
profilestring.MAX = 9999
local TAG = "RuneUI:"
local MAX_DEPTH = 12
-- The largest number read, far past any position, size or sprite id, so no infinite or huge number reaches a
-- setting.
local MAX_NUMBER = 2 ^ 31

-- A reference in version 2 is MARK, then two DIGITS for how far back the run starts less 1, then one for its length
-- less MIN_RUN. A MARK in the text is two.
local MARK = "~"
local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local MIN_RUN = 4
local DIGIT = {}
for i = 1, #DIGITS do
  DIGIT[DIGITS:sub(i, i)] = i - 1
end

-- The literal packed holds, or nil when a reference is cut short or reaches before the start. A reference is at most
-- 67 characters long, so a pasted string expands to a bounded size.
local function unpack(packed)
  local out, n = {}, 0
  local i = 1
  while i <= #packed do
    local c = packed:sub(i, i)
    if c ~= MARK then
      n = n + 1
      out[n] = c
      i = i + 1
    elseif packed:sub(i + 1, i + 1) == MARK then
      n = n + 1
      out[n] = MARK
      i = i + 2
    else
      local high, low, length =
        DIGIT[packed:sub(i + 1, i + 1)], DIGIT[packed:sub(i + 2, i + 2)], DIGIT[packed:sub(i + 3, i + 3)]
      if high == nil or low == nil or length == nil then
        return nil
      end
      local back = high * 64 + low + 1
      if back > n then
        return nil
      end
      for _ = 1, length + MIN_RUN do
        n = n + 1
        out[n] = out[n - back]
      end
      i = i + 4
    end
  end
  return table.concat(out)
end

-- Reads one value of a literal from pos, returning it and the position after it, or nil when it is malformed.
local function read(text, pos, depth)
  local c = text:sub(pos, pos)
  if c == "{" then
    if depth >= MAX_DEPTH then
      return nil
    end
    local t = {}
    local n = 0
    pos = pos + 1
    if text:sub(pos, pos) == "}" then
      return t, pos + 1
    end
    while true do
      local value
      value, pos = read(text, pos, depth + 1)
      if value == nil then
        return nil
      end
      if text:sub(pos, pos) == ":" then
        if type(value) ~= "string" and type(value) ~= "number" then
          return nil
        end
        local key = value
        value, pos = read(text, pos + 1, depth + 1)
        if value == nil then
          return nil
        end
        t[key] = value
      else
        n = n + 1
        t[n] = value
      end
      local after = text:sub(pos, pos)
      pos = pos + 1
      if after == "}" then
        return t, pos
      elseif after ~= "," then
        return nil
      end
    end
  elseif c == '"' then
    local parts = {}
    pos = pos + 1
    while true do
      local stop = text:find('[\\"]', pos)
      if stop == nil then
        return nil
      end
      parts[#parts + 1] = text:sub(pos, stop - 1)
      if text:sub(stop, stop) == '"' then
        return table.concat(parts), stop + 1
      end
      parts[#parts + 1] = text:sub(stop + 1, stop + 1)
      pos = stop + 2
    end
  elseif c == "t" or c == "f" then
    return c == "t", pos + 1
  end
  local number = text:match("^%-?[%d%.]+[eE]?[%-+]?%d*", pos)
  local value = number and tonumber(number)
  if value == nil or math.abs(value) > MAX_NUMBER then
    return nil
  end
  return util.whole(value), pos + #number
end

-- The value the whole of a literal holds, or nil.
local function readLiteral(text)
  local value, after = read(text, 1, 0)
  return after == #text + 1 and value or nil
end

-- What reads the text of each version: 1 is a table literal, 2 the literal with each run of text seen shortly before as
-- a short reference back to it, and 3 what is written. Players keep exports as backups, so a new version is added at
-- the end and none is taken out.
local READERS = {
  readLiteral,
  function(text)
    return readLiteral(unpack(text) or "")
  end,
  squeeze.read,
}

-- The string for a profile called name holding data, { [key] = saved table }, or nil when that is longer than MAX.
function profilestring.write(name, data)
  local packed = squeeze.write({ name = name, data = data })
  local text = packed and TAG .. #READERS .. ":" .. packed
  return text and #text <= profilestring.MAX and text or nil
end

-- The name and data a profile string holds, or nil and a reason: "newer" for a string from a later format, and
-- "unreadable" for anything else that is not a whole RuneUI profile. Spaces and line breaks around it are ignored.
function profilestring.read(text)
  if type(text) ~= "string" then
    return nil, "unreadable"
  end
  text = text:match("^%s*(.-)%s*$")
  if #text > profilestring.MAX then
    return nil, "unreadable"
  end
  local version, start = text:match("^" .. TAG .. "(%d+):()")
  if version == nil then
    return nil, "unreadable"
  end
  local reader = READERS[tonumber(version)]
  if reader == nil then
    return nil, "newer"
  end
  local value = reader(text:sub(start))
  if type(value) ~= "table" or type(value.name) ~= "string" or type(value.data) ~= "table" then
    return nil, "unreadable"
  end
  return value.name, value.data
end

return profilestring
