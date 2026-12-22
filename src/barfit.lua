-- The widths of the resource bars that match another: adrenaline's, or that of the anchored parent, which is what a bar
-- is anchored above or below.
local bardefs = require("src/bardefs")

local barfit = {}

local GROUP = bardefs.GROUP

-- Every bar's width by name. bars holds each one's { width, match }: match is true for adrenaline's width, "parent" for
-- the anchored parent's and false for its own. anchors are src/layout's by name, grouped lists the bars in the stack
-- bars group, which are anchored where the group is, and roomOf(name) gives the width an element takes up, 0 with none.
-- A parent that takes no room passes on its own parent's width, as src/layout closes up past it. A bar with no parent
-- keeps its own width.
function barfit.widths(bars, anchors, grouped, roomOf)
  local inGroup, visiting = {}, {}
  for _, name in ipairs(grouped) do
    inGroup[name] = true
  end
  local widthOf

  local function parentWidth(name)
    local anchor = anchors[inGroup[name] and GROUP or name]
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
    if bar.match == true then
      -- One that adrenaline is anchored to passes its own parent's on, or nil with none.
      if visiting.resource then
        return parentWidth(name)
      end
      return widthOf("resource")
    end
    local parent = bar.match == "parent" and parentWidth(name)
    return parent and math.max(bardefs.WIDTH.min, parent) or bar.width
  end

  local out = {}
  for name in pairs(bars) do
    out[name] = widthOf(name)
  end
  return out
end

-- Gives bar, a src/view resource bar called name, fit(width), which draws it at that width in place of its look's and
-- returns whether its bounds changed, and width(), the width it draws at. Its setLook also returns true where the look
-- sizes it another way, so the caller places the HUD again, which fits it. look() is the look it was last given.
function barfit.wrap(bar, name)
  local setLook = bar.setLook
  local look, width = nil, nil

  local function apply()
    local own = look.bars[name]
    if width == nil or width == own.width then
      return setLook(look)
    end
    local sized = setmetatable({ width = width }, { __index = own })
    return setLook(setmetatable({ bars = { [name] = sized } }, { __index = look }))
  end

  function bar.setLook(new)
    if new == look then
      return false
    end
    local old, own = look and look.bars[name], new.bars[name]
    look = new
    local moved = apply()
    return moved or old ~= nil and (old.width ~= own.width or old.match ~= own.match)
  end

  function bar.fit(to)
    if look == nil or to == bar.width() then
      return false
    end
    width = to
    return apply()
  end

  function bar.width()
    return width or look and look.bars[name].width
  end

  function bar.look()
    return look
  end

  return bar
end

-- Fits every resource bar among elements, by name, to its width for anchors.
function barfit.fit(elements, anchors)
  local look = elements.resource ~= nil and elements.resource.look()
  if not look then
    return
  end
  local group = elements[GROUP]
  local widths = barfit.widths(look.bars, anchors, group ~= nil and group.names() or {}, function(name)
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
