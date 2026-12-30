-- How wide each part of the HUD is that follows another's width: what it is anchored to, or a part the player picked. A
-- part whose width can change has fit(w), which draws it w wide, or for nil at its own size, and keeps itself inside
-- its own limits. What follows a part is as wide as its bounds, or as its lead, a box, where it has one.
local bardefs = require("src/settings/bardefs")

local widthfit = {}

local GROUP = bardefs.GROUP
-- The bar that a resource bar is as wide as with nothing else to follow.
local MAIN = "resource"

-- Fits every one of elements, by name, that can be fitted. matchOf(name) gives what its width follows, as
-- src/settings/savedmatches' does, and anchors and homes are src/lib/layout's by name. The stack bars group's bars are
-- anchored where the group is, and it is as wide as the widest of them.
--
-- "anchor" follows what a part is anchored to on any side, or where that takes no room what it is itself over or
-- under, and so on up. What hangs from the stack bars group follows what the group's home is over or under, so it stays
-- put as the group moves away or its bars go, unless its anchor follows the group. A resource bar that finds nothing is
-- as wide as adrenaline, and any other part has its own size, as one does whose picked part takes no room. Parts that
-- follow each other in a loop settle by the first of them in the alphabet.
function widthfit.fit(elements, anchors, homes, matchOf)
  local group = elements[GROUP]
  local grouped, inGroup = group ~= nil and group.names() or {}, {}
  for _, name in ipairs(grouped) do
    inGroup[name] = true
  end
  local fitted, visiting = {}, {}
  local fit

  -- How wide name is once fitted, 0 for one with no room or that waits for a part being fitted.
  local function widthOf(name)
    local widest = 0
    for _, each in ipairs(name == GROUP and grouped or { name }) do
      local element = elements[each]
      if element ~= nil and fit(each) then
        widest = math.max(widest, (element.lead or element.bounds).w)
      end
    end
    return math.floor(widest + 0.5)
  end

  -- The widest of the group's bars, shown or not, adrenaline's width with none, and 0 while that waits for this.
  local function groupWidth()
    local widest = 0
    for _, name in ipairs(grouped) do
      if fit(name) then
        widest = math.max(widest, elements[name].width())
      end
    end
    return widest > 0 and widest or not visiting[MAIN] and fit(MAIN) and elements[MAIN].width() or 0
  end

  -- The width of the nearest part with room that name hangs from, or nil. beside says whether name's own anchor counts
  -- at a side of its target.
  local function anchoredWidth(name, beside)
    local seen, at = {}, name
    while not seen[at] do
      seen[at] = true
      local anchor = anchors[inGroup[at] and GROUP or at]
      local home = anchor ~= nil and anchor.target == GROUP and not anchor.follow and homes ~= nil and homes[GROUP]
      anchor = home or anchor
      beside = beside and at == name and not home
      if anchor == nil or not beside and (anchor.side == "left" or anchor.side == "right") then
        return nil
      end
      at = anchor.target
      local width = visiting[at] and 0 or widthOf(at)
      if width > 0 then
        return width
      end
    end
  end

  -- What name follows, or nil for its own size, and false while that waits for a part being fitted.
  local function followed(name)
    local match = matchOf(name)
    if not match then
      return nil
    end
    if match ~= "anchor" and not visiting[match] then
      -- The width of a resource bar and of the group holds while they hide.
      local ofGroup = match == GROUP and group ~= nil
      local width = ofGroup and groupWidth() or widthOf(match)
      if width == 0 and ofGroup and name ~= MAIN then
        return false
      end
      width = width == 0 and bardefs.BY_NAME[match] and elements[match] ~= nil and elements[match].width() or width
      return width > 0 and width or nil
    end
    local width = anchoredWidth(name, match == "anchor")
    if width ~= nil then
      return width
    elseif match ~= "anchor" then
      return false
    elseif bardefs.BY_NAME[name] == nil or name == MAIN or elements[MAIN] == nil then
      return nil
    end
    return not visiting[MAIN] and fit(MAIN) and elements[MAIN].width() or nil
  end

  -- Fits name, unless it has been, and returns whether it is.
  function fit(name)
    local element = elements[name]
    if fitted[name] or element.fit == nil then
      return true
    elseif visiting[name] then
      return false
    end
    visiting[name] = true
    local width = followed(name)
    visiting[name] = nil
    if width == false then
      return false
    end
    element.fit(width)
    fitted[name] = true
    return true
  end

  local order = {}
  for name in pairs(elements) do
    order[#order + 1] = name ~= GROUP and name or nil
  end
  table.sort(order)
  for _, name in ipairs(order) do
    fit(name)
  end
  if group ~= nil then
    group.fit(groupWidth())
  end
end

return widthfit
