-- A frame colour that changes with health, as it is saved: { on, missing, marks }, or false for a frame never given
-- one. marks are { at, colour } each, a colour setting's value at a percent of health, from the highest percent down,
-- and the colours between two blend. missing colours the health lost in place of the health left. Pure: an edit
-- returns a new value and leaves the one it took as it was.
local util = require("src/lib/util")

local healthcolour = {}

-- The fewest marks a blend needs, and the most a frame takes.
healthcolour.FEWEST, healthcolour.MOST = 2, 5
-- Where the second mark of a new value sits.
local LOW = 20

-- A stored or chosen value as a frame holds it, without the marks whose colour check refuses or whose percent is out
-- of range or taken, or nil with too few left to blend.
function healthcolour.read(value, check)
  value = util.tableOr(value)
  local marks, taken = {}, {}
  for _, mark in ipairs(util.tableOr(value.marks)) do
    mark = util.tableOr(mark)
    local at = type(mark.at) == "number" and math.tointeger(mark.at)
    local colour = check(mark.colour)
    if at and at >= 0 and at <= 100 and colour ~= nil and not taken[at] and #marks < healthcolour.MOST then
      taken[at] = true
      marks[#marks + 1] = { at = at, colour = colour }
    end
  end
  if #marks < healthcolour.FEWEST then
    return nil
  end
  table.sort(marks, function(a, b)
    return a.at > b.at
  end)
  return { on = value.on == true, missing = value.missing == true, marks = marks }
end

-- A value turned on for a frame coloured colour, blending to low as its health drops.
function healthcolour.new(colour, low)
  return { on = true, missing = false, marks = { { at = 100, colour = colour }, { at = LOW, colour = low } } }
end

-- value with its marks replaced.
local function with(value, marks)
  return { on = value.on, missing = value.missing, marks = marks }
end

-- value with field, "on" or "missing", set to choice.
function healthcolour.set(value, field, choice)
  local out = with(value, value.marks)
  out[field] = choice
  return out
end

-- value with mark i in colour.
function healthcolour.paint(value, i, colour)
  local marks = { table.unpack(value.marks) }
  marks[i] = { at = marks[i].at, colour = colour }
  return with(value, marks)
end

-- value with mark i at a percent, kept between the marks either side of it.
function healthcolour.move(value, i, at)
  local marks = { table.unpack(value.marks) }
  local low = marks[i + 1] and marks[i + 1].at + 1 or 0
  local high = marks[i - 1] and marks[i - 1].at - 1 or 100
  marks[i] = { at = math.max(low, math.min(at, high)), colour = marks[i].colour }
  return with(value, marks)
end

-- value with a new mark at a percent no mark has, and the new mark's place in the list.
function healthcolour.add(value, at, colour)
  local marks = { table.unpack(value.marks) }
  local i = 1
  while marks[i] ~= nil and marks[i].at > at do
    i = i + 1
  end
  table.insert(marks, i, { at = at, colour = colour })
  return with(value, marks), i
end

-- value without mark i.
function healthcolour.remove(value, i)
  local marks = { table.unpack(value.marks) }
  table.remove(marks, i)
  return with(value, marks)
end

return healthcolour
