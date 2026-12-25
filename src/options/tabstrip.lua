-- The tabs of a page along its top, which leave room for the src/options/searchbox at the right.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")

local tabstrip = {}

tabstrip.H = 34
-- The top of the tabs and of what is beside them.
tabstrip.Y = (tabstrip.H - controls.H) // 2
local W, TAB_W, H = draw.WINDOW, controls.W, controls.H

-- Draws tabs, up to five of { id, label }, on parent, w wide, the one whose id is chosen marked. pick(id) runs as
-- another is clicked.
function tabstrip.create(parent, w, tabs, chosen, pick)
  local lineH = draw.px(parent, 1)
  draw.rect(parent, W.popup, 0, 0, w, tabstrip.H - lineH)
  draw.rect(parent, W.line, 0, tabstrip.H - lineH, w, lineH)
  local x, top = grid.PAD, tabstrip.Y
  for _, tab in ipairs(tabs) do
    local edge = draw.hitArea(draw.rect(parent, W.popup, x, top, TAB_W, H))
    local face = draw.inside(parent, W.popup, x, top, TAB_W, H)
    controls.paintChosen(edge, face, tab.id == chosen, W.popup)
    draw.on(edge, "ONCLICK", function()
      pick(tab.id)
    end)
    local label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.CENTRE, x, top, TAB_W, H)
    draw.set(label, "content", tab.label)
    x = x + grid.STEP
  end
end

return tabstrip
