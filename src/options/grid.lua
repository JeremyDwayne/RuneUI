-- Where things line up on a page of the options window, which is one to four columns, each two controls wide. A row of
-- settings fills a column with its name and its control, a tab is a control wide, three buttons fill the last column,
-- and a popup is a column wide inside its edges.
local controls = require("src/ui/controls")
local scrollview = require("src/ui/scrollview")

local grid = {}

-- The space at the sides of a page, and between two controls side by side.
grid.PAD, grid.GAP = 12, 8
-- The space at its right, which holds the scrollbar of a page that needs one.
grid.RIGHT = scrollview.RIGHT
-- How far apart the left edges of two controls side by side are.
grid.STEP = controls.W + grid.GAP
grid.COLUMN_W = grid.STEP + controls.W
-- The width of a button where four of one width side by side fill a column.
grid.SMALL_W = (grid.COLUMN_W + grid.GAP) // 4 - grid.GAP

-- How wide count columns are with the space between them, and how many whole ones fit w.
function grid.width(count)
  return count * (grid.COLUMN_W + grid.GAP) - grid.GAP
end
function grid.columns(w)
  return (w + grid.GAP) // (grid.COLUMN_W + grid.GAP)
end

-- How many controls side by side fit w.
function grid.controls(w)
  return (w + grid.GAP) // grid.STEP
end

return grid
