-- The tabs of a page along its top, which leave room for the src/options/searchbox at the right, or in their place on a
-- page of one column the lists that pick a tab and a part of it.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local picklist = require("src/ui/picklist")
local textfit = require("src/lib/textfit")

local tabstrip = {}

tabstrip.H = 34
-- The top of the tabs and of what is beside them.
tabstrip.Y = (tabstrip.H - controls.H) // 2
local W, H = draw.WINDOW, controls.H

-- How far each of tabs is from the next one in room: a control apart, or an even share of room when that is less, or
-- where a name needs more than that, each as far as its own name needs and an even share of what is left.
local function steps(tabs, room)
  local out, spare, fits = {}, room, true
  local even = math.min(grid.STEP, room // #tabs)
  for i, tab in ipairs(tabs) do
    out[i] = textfit.windowWidth(tab.label, draw.POINTS.body) + grid.GAP
    spare, fits = spare - out[i], fits and out[i] <= even
  end
  for i in ipairs(tabs) do
    out[i] = fits and even or out[i] + spare // #tabs
  end
  return out
end

-- Draws tabs, { id, label } each, on parent, w wide, the one whose id is chosen marked. pick(id) runs as another is
-- clicked.
function tabstrip.create(parent, w, tabs, chosen, pick)
  local lineH = draw.px(parent, 1)
  draw.rect(parent, W.popup, 0, 0, w, tabstrip.H - lineH)
  draw.rect(parent, W.line, 0, tabstrip.H - lineH, w, lineH)
  local x, top = grid.PAD, tabstrip.Y
  local room = (grid.controls(w - x) - 1) * grid.STEP
  for i, step in ipairs(steps(tabs, room)) do
    local tab, tabW = tabs[i], step - grid.GAP
    local edge = draw.hitArea(draw.rect(parent, W.popup, x, top, tabW, H))
    local face = draw.inside(parent, W.popup, x, top, tabW, H)
    controls.paintChosen(edge, face, tab.id == chosen, W.popup)
    draw.on(edge, "ONCLICK", function()
      pick(tab.id)
    end)
    local label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.CENTRE, x, top, tabW, H)
    draw.set(label, "content", tab.label)
    x = x + step
  end
end

-- Draws lists, { name, open(box) } each, side by side across parent, w wide: a box that reads name and opens the list
-- under box, { x, y, w, h } on parent.
function tabstrip.lists(parent, w, lists)
  local listW = (w + grid.GAP) // #lists - grid.GAP
  for i, list in ipairs(lists) do
    local box = { x = (i - 1) * (listW + grid.GAP), y = tabstrip.Y, w = listW, h = H }
    picklist.box(parent, box.x, box.y, box.w, box.h, function()
      list.open(box)
    end)(list.name)
  end
end

return tabstrip
