-- The stack bars group: the src/settings/bardefs stack bars in it, one under another with no gaps for those hidden,
-- placed and moved as one element called bardefs.GROUP.
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")

local stackgroup = {}

-- The space between two bars, and the height of the box edit mode shows for a group with no bars in it.
local GAP = 2
local EMPTY_H = 10

-- The group as a src/elements/view element on root. names() lists the bars in it, top to bottom. pack(elements) sizes
-- it to those that take room, keeping its width with none, and settle(elements, resolved, align) writes where each of
-- them goes into resolved, src/lib/layout positions by name, from the group's own, lined up at its left or right or,
-- for any other align, its middle, and gives each the group's heldX and heldY. reserve(on) gives it a box while it has
-- no bars, which empty then says, and returns whether that changed.
function stackgroup.create(root, names)
  local layer = draw.new(ui.Layer, root)
  local bounds = { x = 0, y = 0, w = 0, h = 0 }
  local group = { layer = layer, bounds = bounds, inUse = false, empty = false }
  local width = 0

  group.names = names

  function group.setLook()
    return false
  end

  -- Sets the width it keeps with no bars.
  function group.fit(to)
    width = to
  end

  function group.reserve(on)
    local changed = on ~= group.empty
    group.empty = on
    return changed
  end

  function group.pack(elements)
    local w, h = 0, 0
    for _, name in ipairs(names()) do
      local b = elements[name].bounds
      if b.h > 0 then
        w, h = math.max(w, b.w), h + (h > 0 and GAP or 0) + b.h
      end
    end
    if h == 0 then
      w, h = width, group.empty and EMPTY_H or 0
    end
    bounds.w, bounds.h = w, h
    draw.size(layer, w, h)
  end

  function group.settle(elements, resolved, align)
    local at = resolved[bardefs.GROUP]
    local y = at.y
    for _, name in ipairs(names()) do
      local element = elements[name]
      local b = element.bounds
      local spare = bounds.w - b.w
      local x = at.x + (align == "left" and 0 or align == "right" and spare or spare // 2)
      resolved[name] = { x = x - b.x, y = y - b.y, anchorX = at.anchorX, anchorY = at.anchorY }
      element.heldX, element.heldY = group.heldX, group.heldY
      y = b.h > 0 and y + b.h + GAP or y
    end
  end

  return group
end

return stackgroup
