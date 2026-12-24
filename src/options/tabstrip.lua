-- The tabs of a page along its top, with the button that searches the settings of every page at the right.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")

local tabstrip = {}

tabstrip.H = 34
local W = draw.WINDOW
local TAB_H, TAB_PAD, TAB_GAP, PAD = 28, 28, 2, 12
local SEARCH_W, SEARCH_H, LENS = 168, 26, 16

-- Draws tabs, { id, label } each, on parent, w wide, the one whose id is chosen marked. pick(id) runs as another is
-- clicked, and find() as the search button is.
function tabstrip.create(parent, w, tabs, chosen, pick, find)
  draw.rect(parent, W.popup, 0, 0, w, tabstrip.H - 1)
  draw.rect(parent, W.line, 0, tabstrip.H - 1, w, 1)
  local x, top = PAD, (tabstrip.H - TAB_H) // 2
  for _, tab in ipairs(tabs) do
    local tabW = labels.windowWidth(tab.label, draw.POINTS.body) + TAB_PAD
    local edge = draw.hitArea(draw.rect(parent, W.popup, x, top, tabW, TAB_H))
    local face = draw.rect(parent, W.popup, x + 1, top + 1, tabW - 2, TAB_H - 2)
    controls.paintChosen(edge, face, tab.id == chosen, W.popup)
    draw.on(edge, "ONCLICK", function()
      pick(tab.id)
    end)
    local label = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.CENTRE, x, top, tabW, TAB_H)
    draw.set(label, "content", tab.label)
    x = x + tabW + TAB_GAP
  end

  x, top = w - PAD - SEARCH_W, (tabstrip.H - SEARCH_H) // 2
  draw.on(draw.hitArea(draw.rect(parent, W.bronze, x, top, SEARCH_W, SEARCH_H)), "ONCLICK", find)
  draw.rect(parent, W.border, x + 1, top + 1, SEARCH_W - 2, SEARCH_H - 2)
  if id.Sprite.AIF_SEARCH_ICON_0 ~= nil then
    local lens = draw.new(ui.Sprite, parent)
    draw.pos(lens, x + 7, top + (SEARCH_H - LENS) // 2)
    draw.size(lens, LENS, LENS)
    draw.icon(lens, id.Sprite.AIF_SEARCH_ICON_0)
  end
  local words = draw.windowText(parent, draw.FONTS.body, ui.AlignMode.TOPLEFT, x + 30, top, SEARCH_W - 32, SEARCH_H)
  draw.set(words, "content", "Search settings")
  draw.set(words, "rgb", W.mutedText)
end

return tabstrip
