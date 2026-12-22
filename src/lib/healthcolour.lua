-- A frame colour that changes with health, as it is saved: { on, left, missing }, or false for a frame never given one.
-- left holds the marks of the health left and missing those of the health lost, { at, colour } each, a colour
-- setting's value at a percent of health, from the highest percent down. The colours between two marks blend, and the
-- first and last hold past them. Pure: an edit names the part it changes, returns a new value and leaves the one it
-- took as it was, and one that changes nothing returns the one it took.
local util = require("src/lib/util")

local healthcolour = {}

-- The most marks a part takes. It keeps one at the fewest.
healthcolour.MOST = 5
-- Where the health left's second mark of a new value sits.
local LOW = 20

-- The stored marks check takes, without one whose percent is out of range or taken.
local function readMarks(stored, check)
  local marks, taken = {}, {}
  for _, mark in ipairs(util.tableOr(stored)) do
    mark = util.tableOr(mark)
    local at = type(mark.at) == "number" and math.tointeger(mark.at)
    local colour = check(mark.colour)
    if at and at >= 0 and at <= 100 and colour ~= nil and not taken[at] and #marks < healthcolour.MOST then
      taken[at] = true
      marks[#marks + 1] = { at = at, colour = colour }
    end
  end
  table.sort(marks, function(a, b)
    return a.at > b.at
  end)
  return marks
end

-- A stored or chosen value as a frame holds it, or nil with a part left without a mark. check returns a mark's colour,
-- or nil to refuse it.
function healthcolour.read(value, check)
  value = util.tableOr(value)
  local left, missing = readMarks(value.left, check), readMarks(value.missing, check)
  if #left == 0 or #missing == 0 then
    return nil
  end
  return { on = value.on == true, left = left, missing = missing }
end

-- A value turned on for a frame coloured colour, its health left blending to low as it drops and its missing health the
-- empty bar's.
function healthcolour.new(colour, low)
  return {
    on = true,
    left = { { at = 100, colour = colour }, { at = LOW, colour = low } },
    missing = { { at = 100, colour = "default" } },
  }
end

-- value turned on or off.
function healthcolour.turn(value, on)
  return value.on == on and value or { on = on, left = value.left, missing = value.missing }
end

-- value with the marks of part replaced by a copy of them that change(copy) edits.
local function with(value, part, change)
  local out = { on = value.on, left = value.left, missing = value.missing }
  out[part] = { table.unpack(value[part]) }
  change(out[part])
  return out
end

-- value with mark i of part in colour.
function healthcolour.paint(value, part, i, colour)
  return with(value, part, function(marks)
    marks[i] = { at = marks[i].at, colour = colour }
  end)
end

-- The lowest and highest percent mark i of part can move to, between the marks either side of it.
function healthcolour.range(value, part, i)
  local over, under = value[part][i - 1], value[part][i + 1]
  return under and under.at + 1 or 0, over and over.at - 1 or 100
end

-- value with mark i of part at a percent, kept within its range.
function healthcolour.move(value, part, i, at)
  local low, high = healthcolour.range(value, part, i)
  at = math.max(low, math.min(at, high))
  if at == value[part][i].at then
    return value
  end
  return with(value, part, function(marks)
    marks[i] = { at = at, colour = marks[i].colour }
  end)
end

-- value with a new mark in part at a percent no mark there has, and the new mark's place in the list.
function healthcolour.add(value, part, at, colour)
  local i = 1
  while value[part][i] ~= nil and value[part][i].at > at do
    i = i + 1
  end
  return with(value, part, function(marks)
    table.insert(marks, i, { at = at, colour = colour })
  end), i
end

-- value without mark i of part.
function healthcolour.remove(value, part, i)
  return with(value, part, function(marks)
    table.remove(marks, i)
  end)
end

return healthcolour
