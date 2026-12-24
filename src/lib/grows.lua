-- The ways a set of icons, bars or frames grows from its first: in one line, or in lines of up to a limit that stack a
-- second way. A setting takes one of grows.WAYS, or of grows.ALL with those that centre each line, and src/lib/layout
-- lays a set out by one. Pure.
--
-- Each is { id, line, wrap, x, y, column, stacks }: line is the way its lines run, a grows.LINES id, and wrap the way
-- they stack, or "off" for one line. x is "left", "right" or "center" and y "up", "down" or "center", nil for a way it
-- does not grow, column says its lines run up or down, and stacks that it has a second way.
local grows = {}

local OFF = { id = "off", label = "Off" }
local DOWN_UP = { { id = "down", label = "Down" }, { id = "up", label = "Up" } }
local RIGHT_LEFT = { { id = "right", label = "Right" }, { id = "left", label = "Left" } }

-- Each way a line can run, with the ways lines of it stack. A setting that takes grows.WAYS offers grows.LINES, and one
-- that takes grows.ALL grows.ALL_LINES.
grows.LINES = {
  { id = "right", label = "Right", x = "right", over = DOWN_UP },
  { id = "left", label = "Left", x = "left", over = DOWN_UP },
  { id = "down", label = "Down", y = "down", over = RIGHT_LEFT },
  { id = "up", label = "Up", y = "up", over = RIGHT_LEFT },
}
grows.ALL_LINES = { table.unpack(grows.LINES) }
table.insert(grows.ALL_LINES, { id = "center", label = "Centre", x = "center", over = DOWN_UP })
table.insert(grows.ALL_LINES, { id = "middle", label = "Middle", y = "center", over = RIGHT_LEFT })

grows.WAYS, grows.ALL, grows.BY_ID = {}, {}, {}
-- The ways lines of each line stack, by its id.
local OVER = {}

local function add(line, over, centred)
  local way = {
    id = line.id .. (over and over.id or ""),
    line = line.id,
    wrap = over and over.id or OFF.id,
    x = line.x or over and over.id,
    y = line.y or over and over.id,
    column = line.y ~= nil,
    stacks = over ~= nil,
  }
  if not centred then
    grows.WAYS[#grows.WAYS + 1] = way
  end
  grows.ALL[#grows.ALL + 1] = way
  grows.BY_ID[way.id] = way
end

for i, line in ipairs(grows.ALL_LINES) do
  local centred = i > #grows.LINES
  OVER[line.id] = line.over
  add(line, nil, centred)
  for _, over in ipairs(line.over) do
    add(line, over, centred)
  end
end

-- What lines running line, a grows.LINES id, can do once one is full: Off, for a single line of any length, or a way to
-- stack. Any other line, such as a setting's own Default, has Off alone.
function grows.wraps(line)
  return { OFF, table.unpack(OVER[line] or {}) }
end

-- The id of the way whose lines run line and stack by wrap, or by the first way such lines can when not by that one.
function grows.with(line, wrap)
  if wrap == OFF.id or OVER[line] == nil then
    return line
  end
  local id = line .. wrap
  return grows.BY_ID[id] and id or line .. OVER[line][1].id
end

return grows
