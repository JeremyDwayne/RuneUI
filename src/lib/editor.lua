-- Where an icon dragged along a bar in the options window lands. Pure.
local util = require("src/lib/util")

local editor = {}

-- Dropping within this share of an icon's width either side of its centre swaps the two instead of inserting.
local SWAP_ZONE = 0.1

-- boxes holds the box of each icon in order, { x, y, w, h }, in lines from the top that each start at the left, and x,
-- y is the cursor. In the line under y, or the last one below them all, returns { kind = "swap", index } over an icon's
-- middle, else { kind = "insert", index } before the icon at index.
function editor.dropTarget(boxes, x, y)
  local index, line = 1, nil
  for i, box in ipairs(boxes) do
    if line == nil and (y < box.y + box.h or box.y == boxes[#boxes].y) then
      index, line = i, box.y
    end
    if box.y == line then
      local centre = box.x + box.w / 2
      if math.abs(x - centre) <= box.w * SWAP_ZONE then
        return { kind = "swap", index = i }
      elseif x > centre then
        index = i + 1
      end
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
