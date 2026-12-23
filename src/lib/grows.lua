-- The ways a set of icons, bars or frames grows from its first: in one line, or in lines of up to a limit that stack a
-- second way. A setting offers grows.WAYS, or grows.ALL with those that centre each line, and src/lib/layout lays a
-- set out by one. Each is { id, label, x, y, column, stacks }: x is "left", "right" or "center" and y "up", "down" or
-- "center", nil for a way it does not grow, column says its lines run up or down, and stacks that it has a second way.
-- Pure.
local grows = {}

local DOWN_UP, RIGHT_LEFT = { "down", "up" }, { "right", "left" }
-- Each way a line runs, with the ways lines of it stack.
local LINES = {
  { id = "right", label = "Right", x = "right", over = DOWN_UP },
  { id = "left", label = "Left", x = "left", over = DOWN_UP },
  { id = "down", label = "Down", y = "down", over = RIGHT_LEFT },
  { id = "up", label = "Up", y = "up", over = RIGHT_LEFT },
  { id = "center", label = "Both ways", x = "center", over = DOWN_UP, centred = true },
  { id = "middle", label = "Up and down", y = "center", over = RIGHT_LEFT, centred = true },
}

grows.WAYS, grows.ALL, grows.BY_ID = {}, {}, {}

local function add(line, over)
  local column = line.y ~= nil
  local way = {
    id = line.id .. (over or ""),
    label = line.label .. (over and " then " .. over or ""),
    x = column and over or line.x,
    y = column and line.y or not column and over or nil,
    column = column,
    stacks = over ~= nil,
  }
  if not line.centred then
    grows.WAYS[#grows.WAYS + 1] = way
  end
  grows.ALL[#grows.ALL + 1] = way
  grows.BY_ID[way.id] = way
end

for _, line in ipairs(LINES) do
  add(line)
  for _, over in ipairs(line.over) do
    add(line, over)
  end
end

return grows
