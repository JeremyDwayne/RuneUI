-- Pure rules for the options window's cooldown editor: where a dragged tile lands.
local util = require("src/lib/util")

local editor = {}

-- Dropping within this fraction of a tile's width either side of its centre swaps instead of inserting.
local SWAP_ZONE = 0.1

-- grid: { count, step, size, perRow } in the grid's own pixels, filling rows of perRow from the top-left;
-- x, y: the cursor in the same space. In the row under y, returns { kind = "swap", index } over a tile's middle, else
-- { kind = "insert", index } before that slot.
function editor.gridDropTarget(grid, x, y)
  local rows = math.max(1, math.ceil(grid.count / grid.perRow))
  local before = util.whole(clamp(y // grid.step, 0, rows - 1)) * grid.perRow
  local index = before + 1
  for i = index, math.min(grid.count, before + grid.perRow) do
    local centre = (i - before - 1) * grid.step + grid.size / 2
    if math.abs(x - centre) <= grid.size * SWAP_ZONE then
      return { kind = "swap", index = i }
    end
    if x > centre then
      index = i + 1
    end
  end
  return { kind = "insert", index = index }
end

-- The settings edit for dropping key, which list holds, on target: { op = "swap", other } or
-- { op = "move", index }, or nil for no change. The index is for src/settings/settings move, which takes the key out
-- before inserting.
function editor.dropAction(list, key, target)
  if target.kind == "swap" then
    local other = list[target.index]
    if other == nil or other == key then
      return nil
    end
    return { op = "swap", other = other }
  end
  local index = target.index
  local from = util.indexOf(list, key)
  if from ~= nil and from < index then
    index = index - 1
  end
  if index == from then
    return nil
  end
  return { op = "move", index = index }
end

return editor
