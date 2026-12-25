-- Whether the resource bars, or the row's timer bars, that an element of edit mode stands for match the width of what
-- they are anchored to, as its Match parent button turns on and off. saved is src/settings/settings and name an
-- element's.
local bardefs = require("src/settings/bardefs")

local matchparent = {}

-- What name stands for: a list of elements with bars, itself or those in the stack bars group, what their match is
-- while they match their parent, and get(bar) and set(bar, field, value) for each one's settings. nil for any other
-- element, such as a row shown as icons.
function matchparent.bars(saved, name)
  local bars = name == bardefs.GROUP and saved.groupedStacks() or bardefs.BY_NAME[name] and { name } or nil
  if bars ~= nil then
    return bars, "parent", function(bar)
      return saved.resourceBars()[bar]
    end, saved.setResourceBar
  end
  local timers = saved.buffTimers(name)
  if timers ~= nil and timers.show == "bars" then
    return { name }, true, saved.buffTimers, saved.setBuffTimer
  end
end

-- Whether every bar name stands for matches its parent, or nil with no bar, or no parent above or below it.
function matchparent.on(saved, name)
  local anchor = saved.anchors()[name]
  local bars, matching, get = matchparent.bars(saved, name)
  if bars == nil or #bars == 0 or anchor == nil or anchor.side == "left" or anchor.side == "right" then
    return nil
  end
  for _, bar in ipairs(bars) do
    if get(bar).match ~= matching then
      return false
    end
  end
  return true
end

-- Saves the width each of the bars draws at, if name stands for any, as its own, which it takes once it no longer
-- matches or has no parent. elements are src/elements/view's by name.
function matchparent.keepWidth(saved, name, elements)
  local bars, _, _, set = matchparent.bars(saved, name)
  for _, bar in ipairs(bars or {}) do
    set(bar, "width", elements[bar].width())
  end
end

-- Has the bars match their parent, or each keep the width it has.
function matchparent.flip(saved, name, elements)
  local bars, matching, _, set = matchparent.bars(saved, name)
  local match = not matchparent.on(saved, name) and matching
  matchparent.keepWidth(saved, name, elements)
  for _, bar in ipairs(bars) do
    set(bar, "match", match)
  end
end

return matchparent
