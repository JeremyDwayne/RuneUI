-- Where things line up on a page of the options window, which is three columns, each two controls wide. A row of
-- settings fills a column with its name and its control, a tab is a control wide, three buttons fill the last column,
-- and a popup is a column wide inside its edges.
local controls = require("src/ui/controls")
local scrollbar = require("src/ui/scrollbar")

local grid = {}

-- The space at the sides of a page, and between two controls side by side.
grid.PAD, grid.GAP = 12, 8
-- The space at its right, which holds the scrollbar of a page that needs one, with some of it at each side of that.
grid.BAR_GAP = 2
grid.RIGHT = scrollbar.WIDTH + 2 * grid.BAR_GAP
-- How far apart the left edges of two controls side by side are.
grid.STEP = controls.W + grid.GAP
grid.COLUMN_W = grid.STEP + controls.W
grid.W = 3 * grid.COLUMN_W + 2 * grid.GAP

return grid
