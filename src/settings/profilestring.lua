-- The text a profile is shared as: "RuneUI:2:" then a compact table literal of the profile's name and saved tables,
-- packed so that each run of text seen shortly before is a short reference back to it. Version 1 strings hold the
-- literal unpacked. src/settings/profiles writes it on Export and reads it on Import. Pure. The reader is RuneUI's own,
-- so a pasted string is only ever data: tables, strings, numbers and booleans, with its nesting and numbers capped.
--
-- The game's text field takes 9,999 characters, so a longer string is shared in as many parts as it needs, each copied
-- and pasted by itself: "RuneUI:3:", a hash of the string, which part of how many it is, such as "1/3", its share of
-- the string, and a hash of all that, by which the reader knows the part is whole.
local util = require("src/lib/util")

local profilestring = {}

local TAG = "RuneUI:"
-- The format version written, and what a part starts with: a version of its own, so that a RuneUI from before parts
-- asks for an update.
local VERSION = 2
local PART = TAG .. "3:"
-- The game's text field's limit, and how much of a string each part holds, which leaves room for the rest of the part.
profilestring.MAX = 9999
local SHARE = 9900
local MAX_DEPTH = 12
-- The largest number read, far past any position, size or sprite id, so no infinite or huge number reaches a
-- setting.
local MAX_NUMBER = 2 ^ 31

-- A packed reference is MARK, then two DIGITS for how far back the run starts less 1, then one for its length less
-- MIN_RUN. A MARK in the text packs as two. Runs are MIN_RUN to MAX_RUN long and start at most WINDOW back, and
-- packing tries the last CHAIN places each run start was seen.
local MARK = "~"
local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local MIN_RUN, MAX_RUN, WINDOW, CHAIN = 4, 67, 4096, 32
local DIGIT = {}
for i = 1, #DIGITS do
  DIGIT[DIGITS:sub(i, i)] = i - 1
end

local function digit(n)
  return DIGITS:sub(n + 1, n + 1)
end

-- text with each run of at least MIN_RUN characters that appeared within WINDOW before replaced by a reference.
local function pack(text)
  local out, seen = {}, {}
  local byte = string.byte
  local i, n = 1, #text
  while i <= n do
    local length, back = 0, 0
    local places = seen[text:sub(i, i + MIN_RUN - 1)]
    if places ~= nil and i + MIN_RUN - 1 <= n then
      for c = #places, math.max(1, #places - CHAIN + 1), -1 do
        local from = places[c]
        if i - from > WINDOW then
          break
        end
        local l = MIN_RUN
        while l < MAX_RUN and i + l <= n and byte(text, from + l) == byte(text, i + l) do
          l = l + 1
        end
        if l > length then
          length, back = l, i - from
        end
      end
    end
    local step = 1
    if length >= MIN_RUN then
      step = length
      out[#out + 1] = MARK .. digit((back - 1) // 64) .. digit((back - 1) % 64) .. digit(length - MIN_RUN)
    else
      local c = text:sub(i, i)
      out[#out + 1] = c == MARK and MARK .. MARK or c
    end
    for j = i, i + step - 1 do
      local run = text:sub(j, j + MIN_RUN - 1)
      local list = seen[run]
      if list == nil then
        list = {}
        seen[run] = list
      end
      list[#list + 1] = j
    end
    i = i + step
  end
  return table.concat(out)
end

-- The text pack made packed, or nil when a reference is cut short or reaches before the start. Its length is at
-- most MAX_RUN for every 4 characters of packed, so a pasted string expands to a bounded size.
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

local write

-- Orders keys by type, then numbers by value and strings by text, so a table always writes the same way.
local function before(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then
    return ta < tb
  end
  return a < b
end

-- A quote or backslash is written after a backslash, and what a text field may not keep, as it is not printable ASCII,
-- as "\x" and two hex digits for each byte.
local function writeString(s, out)
  s = s:gsub('[\\"]', "\\%0"):gsub("[^ -~]", function(c)
    return ("\\x%02x"):format(c:byte())
  end)
  out[#out + 1] = '"' .. s .. '"'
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
  local out = {}
  write({ name = name, data = data }, out)
  return TAG .. VERSION .. ":" .. pack(table.concat(out))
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
      local byte = text:match("^x(%x%x)", stop + 1)
      parts[#parts + 1] = byte and string.char(tonumber(byte, 16)) or text:sub(stop + 1, stop + 1)
      pos = stop + (byte and 4 or 2)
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
  local version, start = text:match("^" .. TAG .. "(%d+):()")
  if version == nil then
    return nil, "unreadable"
  end
  if tonumber(version) > VERSION then
    return nil, "newer"
  end
  local body = text:sub(start)
  if tonumber(version) >= 2 then
    body = unpack(body)
    if body == nil then
      return nil, "unreadable"
    end
  end
  local value, after = read(body, 1, 0)
  if value == nil or after ~= #body + 1 or type(value) ~= "table" then
    return nil, "unreadable"
  end
  if type(value.name) ~= "string" or type(value.data) ~= "table" then
    return nil, "unreadable"
  end
  return value.name, value.data
end

-- The strings to share text as, which write gave: itself when a text field holds it, else its parts in order.
function profilestring.split(text)
  if #text <= profilestring.MAX then
    return { text }
  end
  local parts, whole, count = {}, util.hash(text), (#text + SHARE - 1) // SHARE
  for i = 1, count do
    local part = ("%s%s:%d/%d:%s"):format(PART, whole, i, count, text:sub((i - 1) * SHARE + 1, i * SHARE))
    parts[i] = part .. ":" .. util.hash(part)
  end
  return parts
end

-- Returns take(text), which reads the strings of split as a player pastes them. A whole string, or the last of its
-- parts to come, in any order, gives what read does. Any other part gives nil, "part" and { which it is, how many there
-- are, the first still to come }, and one with some of it missing or changed nil and "cut". The parts of one profile
-- are kept until a part of another comes.
function profilestring.reader()
  local shares, from = {}, nil
  return function(text)
    if type(text) ~= "string" or not text:match("^%s*" .. PART) then
      return profilestring.read(text)
    end
    local part, check = text:match("^%s*(.*):(%x+)%s*$")
    local whole, at, of, share = (part or ""):match("^" .. PART .. "(%x+):(%d%d?%d?)/(%d%d?%d?):(.*)$")
    if whole == nil or util.hash(part) ~= check then
      return nil, "cut"
    end
    if whole ~= from then
      shares, from = {}, whole
    end
    at, of = tonumber(at), tonumber(of)
    shares[at] = share
    for i = 1, of do
      if shares[i] == nil then
        return nil, "part", { at, of, i }
      end
    end
    local all = table.concat(shares, "", 1, of)
    shares, from = {}, nil
    return profilestring.read(all)
  end
end

return profilestring
