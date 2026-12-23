-- The two rows that set which way a set of icons, bars or frames grows: Grow, and under it how many go in a line, whose
-- label says whether that is a row or a column, faded while it grows in one line with no end.
local grows = require("src/lib/grows")

local growrows = {}

-- Wide enough for the longest way's label.
local GROW_W = 184

-- field makes a row, as src/ui/form fields returns it. noun is what is counted, such as "Icons". grow and limit are
-- { name, row }: the setting each row saves and what src/ui/form takes for it, choices for grow and limits for limit.
function growrows.create(field, noun, grow, limit)
  grow.row.boxW = GROW_W
  local growRow = field("dropdown", "Grow", grow.name, grow.row)
  local function way()
    return grows.BY_ID[growRow.get()]
  end
  limit.row.faded = function()
    return way() == nil or not way().stacks
  end
  local function label()
    return noun .. (way() ~= nil and way().column and " per column" or " per row")
  end
  return { growRow, field("stepper", label, limit.name, limit.row) }
end

return growrows
