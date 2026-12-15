-- The text a profile is shared as: "RuneUI:1:" then a compact table literal of the profile's name and saved
-- tables. src/profiles writes it on Export and reads it on Import. Pure. The reader is RuneUI's own, so a pasted
-- string is only ever data: tables, strings, numbers and booleans, with its length, nesting and numbers capped.
local util = require("src/util")

local profilestring = {}

-- The format version written, and the longest string read, the game's text field's limit.
local VERSION = 1
profilestring.MAX = 9999
local TAG = "RuneUI:"
local MAX_DEPTH = 12
-- The largest number read, far past any position, size or sprite id, so no infinite or huge number reaches a
-- setting.
local MAX_NUMBER = 2 ^ 31

local write

-- Orders keys by type, then numbers by value and strings by text, so a table always writes the same way.
local function before(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then
    return ta < tb
  end
  return a < b
end

local function writeString(s, out)
  out[#out + 1] = '"' .. s:gsub('[\\"]', "\\%0") .. '"'
end

local function writeTable(t, out)
  out[#out + 1] = "{"
  local n = #t
  local first = true
  local function comma()
    if not first then
      out[#out + 1] = ","
    end
    first = false
  end
  for i = 1, n do
    comma()
    write(t[i], out)
  end
  local keys = {}
  for k in pairs(t) do
    local listed = math.type(k) == "integer" and k >= 1 and k <= n
    if not listed and (type(k) == "string" or type(k) == "number") then
      keys[#keys + 1] = k
    end
  end
  table.sort(keys, before)
  for _, k in ipairs(keys) do
    comma()
    write(k, out)
    out[#out + 1] = ":"
    write(t[k], out)
  end
  out[#out + 1] = "}"
end

-- Appends value's text to out. Values of other types write as false, which every loader reads as missing.
function write(value, out)
  local kind = type(value)
  if kind == "table" then
    writeTable(value, out)
  elseif kind == "string" then
    writeString(value, out)
  elseif kind == "number" then
    value = util.whole(value)
    out[#out + 1] = math.type(value) == "integer" and tostring(value) or string.format("%.14g", value)
  else
    out[#out + 1] = value == true and "t" or "f"
  end
end

-- The string for a profile called name holding data, { [key] = saved table }.
function profilestring.write(name, data)
  local out = { TAG, tostring(VERSION), ":" }
  write({ name = name, data = data }, out)
  return table.concat(out)
end

-- Reads one value of text from pos, returning it and the position after it, or nil when it is malformed.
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
  if tonumber(version) > VERSION then
    return nil, "newer"
  end
  local value, after = read(text, start, 0)
  if value == nil or after ~= #text + 1 or type(value) ~= "table" then
    return nil, "unreadable"
  end
  if type(value.name) ~= "string" or type(value.data) ~= "table" then
    return nil, "unreadable"
  end
  return value.name, value.data
end

return profilestring
