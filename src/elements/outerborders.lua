-- The outer borders round the HUD's elements: a src/elements/gameframe behind each element that has a border of
-- src/settings/outerborder's. Elements keep their size, and are placed as they are with no borders, then moved apart by
-- the room their borders take, so an anchor's gap is the space between two borders. Bars in line, stacked at one width,
-- take none, and share a border where theirs would meet, which goes round those of them that show.
local bardefs = require("src/settings/bardefs")
local draw = require("src/ui/draw")
local gameframe = require("src/elements/gameframe")
local layout = require("src/lib/layout")
local outerborder = require("src/settings/outerborder")
local util = require("src/lib/util")

local outerborders = {}

-- How far off in width and place bars in line can be.
local SLIP = 2
-- The most elements with no size that one is looked for past.
local MOST = 8
local NONE = {}
local FACING = { left = "right", right = "left", top = "bottom", bottom = "top" }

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

-- b, a rect, with reach, an outerborder.reach, more round it.
local function grown(b, reach)
  return {
    x = b.x - reach.side,
    y = b.y - reach.top,
    w = b.w + 2 * reach.side,
    h = b.h + reach.top + reach.foot,
  }
end

-- The box round two rects.
local function round(a, b)
  local x, y = math.min(a.x, b.x), math.min(a.y, b.y)
  return { x = x, y = y, w = math.max(a.x + a.w, b.x + b.w) - x, h = math.max(a.y + a.h, b.y + b.h) - y }
end

-- How far element's border goes past side of its bounds.
local function roomOn(element, side)
  local a, b = element.around, element.bounds
  if a == nil then
    return 0
  elseif side == "left" then
    return b.x - a.x
  elseif side == "right" then
    return a.x + a.w - b.x - b.w
  elseif side == "top" then
    return b.y - a.y
  end
  return a.y + a.h - b.y - b.h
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

-- Gives each of elements, by name, its border as saved says: outer and titled, whether that has a title bar, and
-- around, the box round it and the element's bounds. For elements by another key, names has the name of each. One whose
-- border goes round part of its bounds has framed, that part, and one with nothing in it now has bare.
function outerborders.fit(elements, saved, names)
  for key, element in pairs(elements) do
    local name = names and names[key] or key
    local outer, title = outerborder.ofElement(saved, name, element.tier)
    element.outer, element.titled, element.around, element.outerBox = outer, title ~= nil, nil, nil
    element.lines = name == bardefs.GROUP or bardefs.BY_NAME[name] ~= nil or saved.cooldownBar(name) ~= nil
    if outer ~= nil and hasRoom(element) then
      local reach, first = outerborder.reach(outer, element.titled), element.bounds.first
      element.around = round(element.bounds, grown(heldOf(element), reach))
      element.around.first = first and grown(first, reach)
      element.outerBox = element.around
    end
  end
end

-- How far apart element is from target, the element it is placed against on side, where the two are in line at r and t,
-- their rects. Nil where they are not.
local function spaceInLine(element, target, side, r, t)
  local across = side == "left" or side == "right"
  if across or element.outer == nil or element.outer ~= target.outer or not (element.lines and target.lines) then
    return nil
  end
  local space = side == "top" and t.y - r.y - r.h or r.y - t.y - t.h
  local straight = math.abs(r.x - t.x) <= SLIP and math.abs(r.w - t.w) <= SLIP
  return straight and space >= 0 and space or nil
end

-- How far across and down element goes, past its anchor's gap, from target, the element it is placed against on side:
-- by the room their two borders take, or 0 where they are in line at r and t, their rects.
function outerborders.apart(element, target, side, r, t)
  if spaceInLine(element, target, side, r, t) ~= nil then
    return 0, 0
  end
  local room = roomOn(element, FACING[side]) + roomOn(target, side)
  if side == "left" or side == "right" then
    return side == "left" and -room or room, 0
  end
  return 0, side == "top" and -room or room
end

-- Takes the border of element away from side of its outerBox, where it meets that of one that shares it.
local function join(element, side)
  local box, b = util.copy(element.outerBox), element.bounds
  if side == "top" then
    box.y, box.h = b.y, box.y + box.h - b.y
  else
    box.h = b.y + b.h - box.y
  end
  element.outerBox = box
end

-- Moves elements, by name, apart from where src/lib/layout's resolve put them with anchors and no borders. resolved,
-- against and onto are what that returned, the first two of which this changes to match. Gives each element onto, the
-- name of the one it is placed against, clear, how far past the upper or left one's edge their gap starts, sharing, the
-- one whose border it is in, and outerBox, its around without the sides that are inside a shared border.
function outerborders.spread(elements, anchors, resolved, against, onto)
  local bare, moved, any = {}, {}, false
  for _, element in pairs(elements) do
    element.onto, element.clear, element.sharing, element.outerBox = nil, 0, nil, element.around
    any = any or element.around ~= nil
  end
  if not any then
    return
  end
  for name, element in pairs(elements) do
    bare[name] = layout.rect(resolved[name], element.bounds)
  end
  -- How far the element called name moves, as x and y.
  local function shift(name)
    if moved[name] ~= nil then
      return moved[name].x, moved[name].y
    end
    local by = { x = 0, y = 0 }
    moved[name] = by
    local target = onto[name]
    if target == nil then
      return 0, 0
    end
    by.x, by.y = shift(target)
    local r = against[name]
    against[name] = { x = r.x + by.x, y = r.y + by.y, w = r.w, h = r.h }
    local element = elements[name]
    for _ = 1, MOST do
      if target == nil or hasRoom(elements[target]) then
        break
      end
      target = onto[target]
    end
    local beside, side = elements[target], anchors[name].side
    local across = side == "left" or side == "right"
    if hasRoom(element) and hasRoom(beside) then
      local x, y = outerborders.apart(element, beside, side, bare[name], bare[target])
      by.x, by.y = by.x + x, by.y + y
      element.onto = target
      if x ~= 0 or y ~= 0 then
        local first = (side == "left" or side == "top") and element or beside
        element.clear = roomOn(first, across and "right" or "bottom")
      end
    end
    resolved[name].x, resolved[name].y = resolved[name].x + by.x, resolved[name].y + by.y
    return by.x, by.y
  end
  for name in pairs(elements) do
    shift(name)
  end
  for name, element in pairs(elements) do
    local target, side = elements[element.onto], anchors[name] and anchors[name].side
    local space = target and spaceInLine(element, target, side, bare[name], bare[element.onto])
    if
      space ~= nil
      and space <= roomOn(element, FACING[side]) + roomOn(target, side)
      and ownerOf(target) ~= element
    then
      element.sharing = target
      join(element, FACING[side])
      join(target, side)
    end
  end
end

-- Draws the border of element, which is placed at at, round those of parts, { layers, boxes }, that show, or round them
-- all while none does. The boxes are from where at is.
local function goRound(element, at, parts)
  local shown, all
  for i, box in ipairs(parts.boxes) do
    all = all and round(all, box) or box
    if draw.shows(parts.layers[i]) then
      shown = shown and round(shown, box) or box
    end
  end
  local box = shown or all
  element.frame.fit({ x = box.x - at.x, y = box.y - at.y, w = box.w, h = box.h }, element.outer, element.titled)
  element.frame.place(at)
end

-- Draws the borders of elements, by name, placed at resolved, src/lib/layout positions. Each goes round what shows of
-- the elements in it, and shrinks and grows as they hide and show. One that others are drawn in has names, which lists
-- those.
function outerborders.draw(elements, resolved)
  -- What each border goes round, by the element whose it is, as goRound takes it.
  local held = {}
  for name, element in pairs(elements) do
    if element.outerBox ~= nil and not element.bare then
      local owner = ownerOf(element)
      for _, each in ipairs(element.names and element.names() or { name }) do
        local b, at = heldOf(elements[each]), resolved[each]
        if b.h > 0 then
          local parts = held[owner] or { layers = {}, boxes = {} }
          held[owner] = parts
          parts.layers[#parts.layers + 1] = elements[each].layer
          parts.boxes[#parts.boxes + 1] = { x = at.x + b.x, y = at.y + b.y, w = b.w, h = b.h }
        end
      end
    end
  end
  for name, element in pairs(elements) do
    local parts = held[element]
    if parts ~= nil then
      element.frame = element.frame or gameframe.create(draw.behind(element.layer))
      draw.showWith(element.frame.layer, parts.layers, function()
        goRound(element, resolved[name], parts)
      end)
    elseif element.frame ~= nil then
      draw.showWith(element.frame.layer, NONE)
    end
  end
end

return outerborders
