-- The tabs of a page along its top, which leave room for the src/options/searchbox at the right.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")

local tabstrip = {}

tabstrip.H = 34
-- The top of the tabs and of what is beside them.
tabstrip.Y = (tabstrip.H - controls.H) // 2
local W, H = draw.WINDOW, controls.H
-- The most tabs that are as wide as a control. More of them share the room those take.
local WIDE = 5

-- Draws tabs, { id, label } each, on parent, w wide, the one whose id is chosen marked. pick(id) runs as another is
-- clicked.
function tabstrip.create(parent, w, tabs, chosen, pick)
  local lineH = draw.px(parent, 1)
  draw.rect(parent, W.popup, 0, 0, w, tabstrip.H - lineH)
  draw.rect(parent, W.line, 0, tabstrip.H - lineH, w, lineH)
  local x, top = grid.PAD, tabstrip.Y
  local step = WIDE * grid.STEP // math.max(WIDE, #tabs)
  local tabW = step - grid.GAP
  for _, tab in ipairs(tabs) do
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

return tabstrip
