-- The outer borders round the HUD's elements: a src/elements/gameframe behind each element that has a border of
-- src/settings/outerborder's. An element keeps its size and place, and its outerBox, what others are placed against,
-- takes in the border. Bars stacked at one width share a border, which src/elements/view's place moves with the first
-- of them. One whose border goes round part of its bounds has framed, that part.
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local gameframe = require("src/elements/gameframe")
local outerborder = require("src/settings/outerborder")

local outerborders = {}

-- How far apart bars that share a border can be, and how far off in width and place.
local GAP, SLIP = 8, 2
-- The most elements with no room that a bar is looked for past.
local MOST = 8
local NONE = {}

-- What element's border goes round.
local function heldOf(element)
  return element.framed or element.bounds
end

local function hasRoom(element)
  return element ~= nil and element.bounds.w > 0 and element.bounds.h > 0
end

-- The element whose border element's is part of, itself for one of its own.
local function ownerOf(element)
  while element.sharing ~= nil do
    element = element.sharing
  end
  return element
end

-- b, a rect, with reach, { left, top, right, foot }, more round it.
local function grown(b, reach)
  return {
    x = b.x - reach.left,
    y = b.y - reach.top,
    w = b.w + reach.left + reach.right,
    h = b.h + reach.top + reach.foot,
  }
end

-- The box round two rects.
local function round(a, b)
  local x, y = math.min(a.x, b.x), math.min(a.y, b.y)
  return { x = x, y = y, w = math.max(a.x + a.w, b.x + b.w) - x, h = math.max(a.y + a.h, b.y + b.h) - y }
end

-- Whether any of elements, by name, has another border than it was last fitted for, as saved, src/settings/settings,
-- says.
function outerborders.changed(elements, saved)
  for name, element in pairs(elements) do
    local outer, title = outerborder.ofElement(saved, name, element.tier)
    if outer ~= element.outer or (title ~= nil) ~= (element.titled == true) then
      return true
    end
  end
  return false
end

-- Gives each of elements, by name, its border as saved says and the box that goes with it. anchors and homes are
-- src/lib/layout's. For elements by another key, names has the name of each.
function outerborders.fit(elements, anchors, homes, saved, names)
  names = names or {}
  local reaches = {}
  for name, element in pairs(elements) do
    local outer, title = outerborder.ofElement(saved, names[name] or name, element.tier)
    element.outer, element.titled, element.outerBox, element.sharing = outer, title ~= nil, nil, nil
    if outer ~= nil and hasRoom(element) then
      local reach = outerborder.reach(outer, element.titled)
      reaches[name] = { left = reach.side, top = reach.top, right = reach.side, foot = reach.foot }
    end
  end

  local function isBar(name)
    name = names[name] or name
    return name == bardefs.GROUP or bardefs.BY_NAME[name] ~= nil or saved.cooldownBar(name) ~= nil
  end

  -- The bar whose border the one called name shares, past any with no room, and the side of it that name is on.
  local function sharedWith(name)
    local anchor = isBar(name) and anchors[name] or nil
    if anchor == nil or anchor.gap < 0 or anchor.gap > GAP or math.abs(anchor.offset) > SLIP then
      return nil
    end
    local side, at = anchor.side, anchor
    for _ = 1, MOST do
      if at == nil or at.side ~= side or not isBar(at.target) then
        return nil
      elseif reaches[at.target] ~= nil then
        local one, other = elements[name], elements[at.target]
        local alike = one.outer == other.outer and math.abs(one.bounds.w - other.bounds.w) <= SLIP
        return alike and (side == "top" or side == "bottom") and at.target or nil, side
      end
      at = homes ~= nil and homes[at.target] or anchors[at.target]
    end
  end

  -- The reach of each bar with one that shares its border between it and what it is placed against: past that one.
  local pasts = {}
  for name, reach in pairs(reaches) do
    local target, side = sharedWith(name)
    if target ~= nil and ownerOf(elements[target]) ~= elements[name] then
      elements[name].sharing = elements[target]
      local above, below = reach, reaches[target]
      if side == "bottom" then
        above, below = below, above
      end
      above.foot, below.top = 0, 0
      local anchor = homes ~= nil and homes[target] or anchors[target]
      if anchor ~= nil and (anchor.side == "top" or anchor.side == "bottom") and anchor.side ~= side then
        local past = elements[name].bounds.h + anchors[name].gap
        pasts[target] = { left = reach.left, right = reach.right, top = reach.top + past, foot = reach.foot + past }
      end
    end
  end
  for name, reach in pairs(reaches) do
    local element = elements[name]
    -- One in the border of what it is placed against stays as near as that.
    local past = element.sharing == nil and pasts[name] or nil
    local first = element.bounds.first or past and element.bounds
    element.outerBox = round(element.bounds, grown(heldOf(element), reach))
    element.outerBox.first = first and grown(first, past or reach)
  end
end

-- Draws the borders of elements, by name, placed at resolved, src/lib/layout positions.
function outerborders.draw(elements, resolved)
  -- What each element with a border draws it round, and the layers it shows with.
  local held, layers = {}, {}
  for name, element in pairs(elements) do
    if element.outerBox ~= nil then
      local owner = ownerOf(element)
      local b, at = heldOf(element), resolved[name]
      local box = { x = at.x + b.x, y = at.y + b.y, w = b.w, h = b.h }
      held[owner] = held[owner] and round(held[owner], box) or box
      layers[owner] = layers[owner] or {}
      table.insert(layers[owner], element.layer)
    end
  end
  for name, element in pairs(elements) do
    local box = held[element]
    if box ~= nil then
      element.frame = element.frame or gameframe.create(draw.behind(element.layer))
      box.x, box.y = box.x - resolved[name].x, box.y - resolved[name].y
      element.frame.fit(box, element.outer, element.titled)
    end
    if element.frame ~= nil then
      draw.showWith(element.frame.layer, layers[element] or NONE)
    end
  end
end

return outerborders
