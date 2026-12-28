-- Turns a table of settings into short text and back. write(value) returns the text, or nil when value is past the
-- limits below, and read(text) the value, or nil when the text is cut short or changed. Pure.
-- src/settings/profilestring shares profiles with it.
--
-- A profile is mostly the same names in the same order, with values that repeat. So each name and value is found by
-- yes or no questions, such as whether it is the one that followed last time, and the text holds only the answers.
-- How often a question was answered yes decides its room: an answer that nearly always comes takes a small part of
-- a bit. Reading asks the same questions in the same order, so one walk over the table does both ways.
--
-- Players keep these texts as backups, and a text only reads by the very questions and numbers that wrote it. So a
-- change to any of them is a new version in src/settings/profilestring, with this reader kept for the texts out there.
local util = require("src/lib/util")

local squeeze = {}

-- The characters of the text: those of a keyboard without the space and without * _ ~ ` | \ < > and :, which chat
-- programs or the game read as formatting. 5 of these 85 hold 4 bytes.
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!\"#$%&'()+,-./;=?@[]^{}"
local BASE = #DIGITS

-- What is neither written nor read, far past any profile, so text made by hand cannot keep the game busy: tables
-- within tables, names, values and characters in all, and the size of a number. Raising one needs no new version.
local MAX_DEPTH, MAX_STEPS, MAX_NUMBER = 12, 100000, 2 ^ 31

-- The types of value written.
local WRITTEN = { table = true, string = true, number = true, boolean = true }

-- Stand in for a value in the walk: a table, the end of one, an entry of a list, and what comes before the first.
local TABLE, END, ITEM, START = {}, {}, {}, {}

-- A place keeps the last KEPT values seen there, and how often in a row the latest came again, up to SURE.
local KEPT, SURE = 8, 7

-- A question's chance of a yes, out of 65536, and in the low 5 bits how often it was asked, up to SETTLED. The first
-- answers move a chance the most, and it stays FLOOR away from never and always.
local EVEN, SETTLED, FLOOR = 32768 << 5, 16, 512

local WORD = 0xFFFFFFFF

-- Returns ask(chances, i, yes), which answers one question. chances[i] holds its chance, kept up to date here, and
-- without chances it stays even. To write, bytes is nil and yes the answer. To read, the answer comes from bytes.
-- finish() ends the writing and returns its bytes.
--
-- All answers together are one long number. low to high is where it can still lie, and each question splits that
-- range by its chance. Once both ends share their first byte, that byte is settled and moves out.
local function questions(bytes)
  local low, high, held, at = 0, WORD, 0, 0
  local out = {}
  local function nextByte()
    at = at + 1
    held = (held << 8 | (bytes[at] or 0)) & WORD
  end
  if bytes then
    for _ = 1, 4 do
      nextByte()
    end
  end
  local function ask(chances, i, yes)
    local kept = chances and chances[i] or EVEN
    local chance, asked = kept >> 5, kept & 31
    local middle = low + ((high - low) * chance >> 16)
    if bytes then
      yes = held <= middle
    end
    if yes then
      high = middle
      chance = chance + (65535 - chance) // (asked + 2)
    else
      low = middle + 1
      chance = chance - chance // (asked + 2)
    end
    if chances then
      chances[i] = clamp(chance, FLOOR, 65535 - FLOOR) << 5 | math.min(asked + 1, SETTLED)
    end
    while (low ~ high) >> 24 == 0 do
      if bytes then
        nextByte()
      else
        out[#out + 1] = high >> 24
      end
      low = low << 8 & WORD
      high = (high << 8 | 0xFF) & WORD
    end
    return yes
  end
  local function finish()
    out[#out + 1] = (low >> 24) + 1
    return out
  end
  return ask, finish
end

-- t[key], made as an empty table first when there is none.
local function within(t, key)
  local found = t[key]
  if found == nil then
    found = {}
    t[key] = found
  end
  return found
end

-- The whole number that value is or spells, such as an item id saved as a name, or nil.
local function wholeOf(value)
  local n = math.tointeger(tonumber(value))
  return n and math.abs(n) <= MAX_NUMBER and tostring(n) == tostring(value) and n or nil
end

-- The keys of t past its list, numbers first, so a table always writes the same way.
local function namedKeys(t)
  local keys = {}
  for key in pairs(t) do
    local listed = math.type(key) == "integer" and key >= 1 and key <= #t
    if type(key) == "string" or type(key) == "number" and not listed then
      keys[#keys + 1] = key
    end
  end
  table.sort(keys, function(a, b)
    if type(a) ~= type(b) then
      return type(a) < type(b)
    end
    return a < b
  end)
  return keys
end

-- v as it is written. A number past the limit, a value of another type and a gap in a list are false, which every
-- loader reads as missing.
local function writable(v)
  if type(v) == "number" then
    return math.abs(v) <= MAX_NUMBER and util.whole(v)
  end
  return WRITTEN[type(v)] ~= nil and v
end

-- Returns spell(kind, before, value), which writes or reads a value that no question about the ones seen before found.
-- before is the value ahead of it. step and refuseIf are those of walk.
local function speller(ask, step, refuseIf)
  local chances = {}
  -- Every value met here so far, and the place of each in that list.
  local met = { TABLE, END, ITEM, true, false }
  local placeOf = {}
  for i, value in ipairs(met) do
    placeOf[value] = i
  end

  -- n as size bits, from the highest. c holds their chances, and without it each is even.
  local function bits(c, size, n)
    local node = 1
    for bit = size - 1, 0, -1 do
      local yes = ask(c, node, n and n >> bit & 1 == 1)
      node = node << 1 | (yes and 1 or 0)
    end
    return node - (1 << size)
  end

  -- A whole number from 0: how many bits it takes, then those bits.
  local function count(kind, n)
    local size = 0
    while ask(within(chances, kind), size, n and n + 1 >> size > 1) do
      size = size + 1
      refuseIf(size > 40)
    end
    return (1 << size | bits(within(chances, kind .. size), size, n and n + 1 - (1 << size))) - 1
  end

  -- Each character has the one before it as a clue.
  local function text(value)
    local out, before = {}, 0
    for i = 1, count("length", value and #value) do
      step()
      before = bits(within(chances, before), 8, value and value:byte(i))
      out[i] = string.char(before)
    end
    return table.concat(out)
  end

  -- A whole number is its distance from the one before it, since the ids in a list mostly climb.
  local function number(kind, from, n)
    local down = ask(within(chances, "down"), kind, n and n < from)
    local far = count(kind, n and math.abs(n - from))
    return from + (down and -far or far)
  end

  -- How a value is written: as one met before, a new text, a whole number, a text that spells one, or any other
  -- number as its text.
  local MET, TEXT, WHOLE, SPELLED, NUMBER = 0, 1, 2, 3, 4
  local function wayOf(value)
    if placeOf[value] then
      return MET
    elseif type(value) == "string" then
      return wholeOf(value) and SPELLED or TEXT
    end
    return wholeOf(value) and WHOLE or NUMBER
  end

  return function(kind, before, value)
    local from = wholeOf(before)
    kind = kind .. (from and "n" or "")
    local way = bits(within(chances, kind .. "way"), 3, value ~= nil and wayOf(value) or nil)
    refuseIf(way > NUMBER)
    if way == MET then
      local size = 0
      while #met - 1 >> size > 0 do
        size = size + 1
      end
      return met[bits(nil, size, value ~= nil and placeOf[value] - 1 or nil) + 1]
    elseif way == TEXT then
      value = text(value)
      met[#met + 1] = value
      placeOf[value] = #met
    elseif way == NUMBER then
      value = tonumber(text(value and string.format("%.14g", value)))
    else
      value = number(kind, from or 0, wholeOf(value))
      refuseIf(math.abs(value) > MAX_NUMBER)
      return way == WHOLE and value or tostring(value)
    end
    refuseIf(value == nil or type(value) == "number" and math.abs(value) > MAX_NUMBER)
    return value
  end
end

-- Goes over value, or over the one ask reads when value is nil, and returns it.
local function walk(ask, value)
  local reading = value == nil
  local chances, steps = {}, 0
  -- Ends the walk of a value past the limits, or of text that write did not make.
  local function refuseIf(wrong)
    if wrong then
      error("refused")
    end
  end
  local function step()
    steps = steps + 1
    refuseIf(steps > MAX_STEPS)
  end
  local spell = speller(ask, step, refuseIf)

  -- One name or value, asking for the values each of places last held, the likeliest place first.
  local function one(kind, places, before, v)
    step()
    local tried, found = {}, nil
    for p, place in ipairs(places) do
      for i, guess in ipairs(place) do
        if found == nil and not tried[guess] then
          tried[guess] = true
          if ask(within(chances, kind .. p), i == 1 and (place.again or 0) or SURE + i, guess == v) then
            found = guess
          end
        end
      end
    end
    if found == nil then
      found = spell(kind, before, v)
      refuseIf(found == nil)
    end
    for _, place in ipairs(places) do
      local at = util.indexOf(place, found)
      place.again = at == 1 and math.min((place.again or 0) + 1, SURE) or (place.again or 0) // 4
      if at then
        table.remove(place, at)
      end
      table.insert(place, 1, found)
      place[KEPT + 1] = nil
    end
    return found
  end

  -- The places: what followed a name or a list's entry, what followed it in one kind of table, and what a name held
  -- in one kind of table and in any. A kind is a name without its numbers, so all custom bars are one.
  local after, afterIn, heldIn, held = {}, {}, {}, {}
  local kinds = {}

  local entries
  local function any(kind, places, before, v, where, depth)
    if not reading then
      v = writable(v)
    end
    local found = one(kind, places, before, type(v) == "table" and TABLE or v)
    refuseIf(found == END or found == ITEM)
    if found == TABLE then
      return entries(v, where, depth + 1)
    end
    return found
  end

  function entries(t, where, depth)
    refuseIf(depth > MAX_DEPTH)
    local keys = t and namedKeys(t)
    local made = {}
    local name, item = START, START
    while true do
      local at = #made + 1
      local nextName
      if t then
        nextName = at <= #t and ITEM or table.remove(keys, 1) or END
      end
      name = one("name", { within(within(afterIn, where), name), within(after, name) }, name, nextName)
      if name == END then
        return made
      elseif name == ITEM then
        made[at] = any("item", { within(after, item) }, item, t and t[at], where, depth)
        item = type(made[at]) == "table" and TABLE or made[at]
      else
        refuseIf(type(name) ~= "string" and type(name) ~= "number")
        local kind = kinds[name] or tostring(name):gsub("%-?%d+", "#")
        kinds[name] = kind
        local places = { within(within(heldIn, where), kind), within(held, kind) }
        made[name] = any("held", places, START, t and t[name], kind, depth)
      end
    end
  end

  return any("held", { {} }, START, value, "", 0)
end

-- A number made from every byte. It goes ahead of them, so that a text cut short or changed is refused.
local function sum(bytes)
  local total = 0
  for _, byte in ipairs(bytes) do
    total = (total * 33 ~ byte) & WORD
  end
  return total
end

-- The 5 characters for a number of 4 bytes.
local function digits(n)
  local out = ""
  for _ = 1, 5 do
    local digit = n % BASE + 1
    out = DIGITS:sub(digit, digit) .. out
    n = n // BASE
  end
  return out
end

function squeeze.write(value)
  local ask, finish = questions(nil)
  if not pcall(walk, ask, value) then
    return nil
  end
  local bytes = finish()
  while #bytes % 4 ~= 0 do
    bytes[#bytes + 1] = 0
  end
  local out = { digits(sum(bytes)) }
  for i = 1, #bytes, 4 do
    out[#out + 1] = digits(bytes[i] << 24 | bytes[i + 1] << 16 | bytes[i + 2] << 8 | bytes[i + 3])
  end
  return table.concat(out)
end

-- Spaces and line breaks in text do not matter, since a chat may add them to a long line.
function squeeze.read(text)
  local bytes, total = {}, nil
  for five in text:gsub("%s", ""):gmatch("..?.?.?.?") do
    local n = 0
    for i = 1, 5 do
      local digit = DIGITS:find(five:sub(i, i), 1, true)
      if #five < 5 or digit == nil then
        return nil
      end
      n = n * BASE + digit - 1
    end
    if total == nil then
      total = n
    else
      for shift = 24, 0, -8 do
        bytes[#bytes + 1] = n >> shift & 0xFF
      end
    end
  end
  if total ~= sum(bytes) then
    return nil
  end
  local ok, value = pcall(walk, (questions(bytes)))
  return ok and value or nil
end

return squeeze
