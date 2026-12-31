-- The box at the right of the tabs that searches the settings of every page as the player types in it. What is found
-- lists under it, and picking a setting opens its page with the setting marked. The box is empty while nothing lists.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local finder = require("src/options/finder")
local grid = require("src/options/grid")
local settingsearch = require("src/options/settingsearch")
local tabstrip = require("src/options/tabstrip")

local searchbox = {}

local MOST_TYPED = 30
-- What is found lists as wide as three controls, the last of them the box, or as a page of one column.
local LIST_W = 3 * grid.STEP - grid.GAP

-- The box at the top right of parent, the window's content, w wide, with its list on under, a layer over parent, whose
-- size is room. groups and show are as settingsearch.finder takes them. opening() runs before the list opens, to let go
-- of what the mouse is on, as no click on something else came first. Returns the src/options/finder that lists what is
-- found.
function searchbox.create(under, parent, room, w, groups, show, opening)
  local field, right = nil, room.w - grid.RIGHT
  local results = finder.create(under, room, function()
    draw.set(field, "content", "")
  end)
  field = controls.inputField(parent, right - w, tabstrip.Y, w, controls.H, MOST_TYPED, true)
  draw.set(field, "emptyText", "Search settings")
  local listW = math.min(LIST_W, right - grid.PAD)
  local box = { x = right - listW, y = tabstrip.Y, w = listW, h = controls.H }
  controls.onEdit(field, function(_, reason, typed)
    if reason ~= ui.InputFieldActionResult.CONTENT_CHANGE then
      -- Leaving the box reports what was typed in it, which can be from before the list closed.
      draw.set(field, "content", results.isOpen() and typed or "")
    elseif typed == "" then
      results.close()
    elseif results.isOpen() then
      results.type(typed)
    else
      opening()
      results.open(settingsearch.finder(groups, show), box, typed)
    end
  end)
  return results
end

return searchbox
