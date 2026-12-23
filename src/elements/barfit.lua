-- The widths of the resource bars that match another: adrenaline's, or that of the anchored parent, which is what a
-- bar is anchored above or below. One with no parent matches adrenaline, and adrenaline itself has its own width. A
-- row of buffs or debuffs shown as timer bars can match its parent too, and keeps its own width with none.
local bardefs = require("src/settings/bardefs")

local barfit = {}

local GROUP = bardefs.GROUP

-- Every bar's width by name. bars holds each one's { width, match }: match is true for adrenaline's width, "parent"
-- for the anchored parent's, "row" for a row's parent's and false for its own. anchors and homes are src/lib/layout's
-- by name, grouped lists the bars in the stack bars group, which are anchored where the group is, and roomOf(name)
-- gives the width an element takes up, 0 with none. A parent that takes no room passes on its own parent's width.
--
-- What hangs from the group takes the width of what the group's home hangs from, so it stays put as the group moves
-- away or its bars go, unless its anchor follows the group.
function barfit.widths(bars, anchors, homes, grouped, roomOf)
  local inGroup, visiting = {}, {}
  for _, name in ipairs(grouped) do
    inGroup[name] = true
  end
  local widthOf

  local function parentWidth(name)
    local anchor = anchors[inGroup[name] and GROUP or name]
    if anchor ~= nil and anchor.target == GROUP and not anchor.follow then
      anchor = homes ~= nil and homes[GROUP] or anchor
    end
    if anchor == nil or anchor.side == "left" or anchor.side == "right" or visiting[name] then
      return nil
    end
    visiting[name] = true
    local target, width = anchor.target, 0
    if target == GROUP then
      for _, each in ipairs(grouped) do
        width = roomOf(each) > 0 and math.max(width, widthOf(each) or 0) or width
      end
    elseif roomOf(target) > 0 then
      width = bars[target] == nil and roomOf(target) or widthOf(target) or 0
    end
    local found = width > 0 and width or parentWidth(target)
    visiting[name] = nil
    return found
  end

  function widthOf(name)
    local bar = bars[name]
    if bar.match == "row" then
      return parentWidth(name) or bar.width
    end
    if bar.match == true and visiting.resource then
      -- One that adrenaline is anchored to passes its own parent's on, or nil with none.
      return parentWidth(name)
    end
    local parent = bar.match == "parent" and parentWidth(name)
    if parent then
      return math.max(bardefs.WIDTH.min, parent)
    end
    if bar.match and name ~= "resource" and not visiting.resource then
      return widthOf("resource")
    end
    return bar.width
  end

  local out = {}
  for name in pairs(bars) do
    out[name] = widthOf(name)
  end
  return out
end

-- Fits every resource bar, and each row that matches its parent, among elements, by name, to its width for anchors and
-- homes.
function barfit.fit(elements, anchors, homes)
  local look = elements.resource ~= nil and elements.resource.look()
  if not look then
    return
  end
  local bars = {}
  for name, bar in pairs(look.bars) do
    bars[name] = bar
  end
  for name, element in pairs(elements) do
    local own = element.matching ~= nil and element.matching()
    if own then
      bars[name] = { width = own, match = "row" }
    end
  end
  local group = elements[GROUP]
  local widths = barfit.widths(bars, anchors, homes, group ~= nil and group.names() or {}, function(name)
    return elements[name] ~= nil and elements[name].bounds.w or 0
  end)
  for name, width in pairs(widths) do
    if elements[name] ~= nil then
      elements[name].fit(width)
    end
  end
  if group ~= nil then
    local widest = 0
    for _, name in ipairs(group.names()) do
      widest = math.max(widest, widths[name])
    end
    group.fit(widest > 0 and widest or widths.resource)
  end
end

return barfit
