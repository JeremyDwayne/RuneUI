-- Whether the resource bars an element of edit mode stands for match the width of what they are anchored to, as its
-- Match parent button turns on and off. saved is src/settings/settings and name an element's.
local bardefs = require("src/settings/bardefs")

local matchparent = {}

-- The resource bars name stands for: itself, those in the stack bars group, or nil for any other element.
function matchparent.bars(saved, name)
  return name == bardefs.GROUP and saved.groupedStacks() or bardefs.BY_NAME[name] and { name } or nil
end

-- Whether every bar name stands for matches its parent, or nil with no bar, or no parent above or below it.
function matchparent.on(saved, name)
  local bars, anchor = matchparent.bars(saved, name), saved.anchors()[name]
  if bars == nil or #bars == 0 or anchor == nil or anchor.side == "left" or anchor.side == "right" then
    return nil
  end
  for _, bar in ipairs(bars) do
    if saved.bars()[bar].match ~= "parent" then
      return false
    end
  end
  return true
end

-- Has the bars match their parent, or go back to what each starts with, which for adrenaline, matching its parent
-- from the start, is its own width.
function matchparent.flip(saved, name)
  local match = matchparent.on(saved, name)
  for _, bar in ipairs(matchparent.bars(saved, name)) do
    local own = bardefs.defaults(bar).match
    saved.setBar(bar, "match", not match and "parent" or own ~= "parent" and own)
  end
end

-- Keeps the width that bars which match their parent have, for clearing name's anchor. elements are
-- src/elements/view's by name.
function matchparent.keepWidth(saved, name, elements)
  if matchparent.on(saved, name) then
    for _, bar in ipairs(matchparent.bars(saved, name)) do
      saved.setBar(bar, "width", elements[bar].width())
    end
  end
end

return matchparent
