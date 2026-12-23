-- The options window's side list of pages: a black column holding each group's name in gold over a button per
-- page. The chosen page's button fills dark gold in a gold edge, and the rest stay plain black. Built once with the
-- window.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")

local pagenav = {}

local set = draw.set
local rect = draw.rect
local COLOURS = draw.WINDOW
local FONTS = draw.FONTS

local GROUP_H = 34
local BUTTON_H = 30
local GAP = 2
local PAD = 6

-- Builds the list on parent at 0, 0, w wide and h tall. pages lists { id, label, group } in order, a heading over the
-- first of each group, and choose(id) runs when a page's button is clicked. Returns show(id), which marks page id
-- chosen.
function pagenav.create(parent, w, h, pages, choose)
  rect(parent, COLOURS.sidebar, 0, 0, w, h)
  rect(parent, COLOURS.line, w - 1, 0, 1, h)
  local buttons = {}
  local y = 0
  local group = nil
  for _, page in ipairs(pages) do
    if page.group ~= group then
      group = page.group
      local heading = draw.windowText(parent, FONTS.small, ui.AlignMode.TOPLEFT, PAD + 6, y + 14, w - 2 * PAD, 16)
      set(heading, "content", group)
      set(heading, "rgb", COLOURS.accent)
      y = y + GROUP_H
    end
    local buttonW = w - 2 * PAD - 1
    local edge = draw.hitArea(rect(parent, COLOURS.sidebar, PAD, y, buttonW, BUTTON_H))
    local face = rect(parent, COLOURS.sidebar, PAD + 1, y + 1, buttonW - 2, BUTTON_H - 2)
    local label = draw.windowText(parent, FONTS.body, ui.AlignMode.TOPLEFT, PAD + 8, y, w - 2 * PAD - 8, BUTTON_H)
    set(label, "content", page.label)
    draw.on(edge, "ONCLICK", function()
      choose(page.id)
    end)
    buttons[page.id] = { edge = edge, face = face }
    y = y + BUTTON_H + GAP
  end

  return function(chosen)
    for id, button in pairs(buttons) do
      controls.paintChosen(button.edge, button.face, id == chosen, COLOURS.sidebar)
    end
  end
end

return pagenav
