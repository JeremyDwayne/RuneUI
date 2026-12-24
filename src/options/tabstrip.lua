-- The tabs of a page along its top, with the button that searches the settings of every page at the right.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")

local tabstrip = {}

tabstrip.H = 34
-- The top of the tabs and of what is beside them.
tabstrip.Y = (tabstrip.H - controls.H) // 2
local W, TAB_W, H, LENS = draw.WINDOW, controls.W, controls.H, 16

-- Draws tabs, up to five of { id, label }, on parent, w wide, the one whose id is chosen marked. pick(id) runs as
-- another is clicked, and find() as the search button is.
function tabstrip.create(parent, w, tabs, chosen, pick, find)
  draw.rect(parent, W.popup, 0, 0, w, tabstrip.H - 1)
  draw.rect(parent, W.line, 0, tabstrip.H - 1, w, 1)
  local x, top = grid.PAD, tabstrip.Y
  for _, tab in ipairs(tabs) do
    local edge = draw.hitArea(draw.rect(parent, W.popup, x, top, TAB_W, H))
    local face = draw.rect(parent, W.popup, x + 1, top + 1, TAB_W - 2, H - 2)
    controls.paintChosen(edge, face, tab.id == chosen, W.popup)
    draw.on(edge, "ONCLICK", function()
      pick(tab.id)
    end)
    local label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.CENTRE, x, top, TAB_W, H)
    draw.set(label, "content", tab.label)
    x = x + grid.STEP
  end

  x = w - grid.PAD - TAB_W
  draw.on(draw.hitArea(draw.rect(parent, W.bronze, x, top, TAB_W, H)), "ONCLICK", find)
  draw.rect(parent, W.border, x + 1, top + 1, TAB_W - 2, H - 2)
  if id.Sprite.AIF_SEARCH_ICON_0 ~= nil then
    local lens = draw.new(ui.Sprite, parent)
    draw.pos(lens, x + 7, top + (H - LENS) // 2)
    draw.size(lens, LENS, LENS)
    draw.icon(lens, id.Sprite.AIF_SEARCH_ICON_0)
  end
  local words = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x + 30, top, TAB_W - 32, H)
  draw.set(words, "content", "Search settings")
  draw.set(words, "rgb", W.mutedText)
end

return tabstrip
