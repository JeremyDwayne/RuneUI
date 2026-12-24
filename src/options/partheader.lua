-- The line over a page's preview: the switch of the part shown at its left, the lists that pick the part and one of its
-- icons in the middle, and buttons for what can be done to it at its right.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local marks = require("src/ui/marks")
local picklist = require("src/ui/picklist")

local partheader = {}

partheader.H = 36
local W = draw.WINDOW
local LEFT, CENTRE = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE
local CONTROL_H, CHECK, GAP = 26, 18, 8
local Y = (partheader.H - CONTROL_H) // 2
-- The width of the part list alone, and of each of two.
local LIST_W, HALF_W = 230, 188
local BUTTON_GAP, BUTTON_PAD = 6, 20

-- Draws the line on parent, w wide, for shown:
--
-- part, icon               the part shown, and the key of the icon of it whose settings show, or nil
-- listed                   whether there is a list to pick the part from
-- note                     optional, words in place of that list
-- parts(box), icons(box)   open the lists under box, { x, y, w, h } on parent
-- buttons                  { label, press } each, from the right
--
-- Returns a function that draws the switch as it is now.
function partheader.create(parent, w, shown)
  local part, switch = shown.part, nil
  if part.enable ~= nil and shown.icon == nil then
    switch = controls.check(parent, 0, (partheader.H - CHECK) // 2, CHECK, part.enable.set)
    local label = draw.windowText(parent, draw.FONTS.body, LEFT, CHECK + GAP, 0, 200, partheader.H)
    draw.set(label, "content", part.enable.label)
  end

  local function list(x, listW, name, open)
    picklist.box(parent, x, Y, listW, CONTROL_H, function()
      open({ x = x, y = Y, w = listW, h = CONTROL_H })
    end)(name)
  end
  if shown.listed and part.icons ~= nil then
    local x = (w - marks.SIZE) // 2
    list(x - GAP - HALF_W, HALF_W, part.label, shown.parts)
    marks.draw(parent, "right", x, (partheader.H - marks.SIZE) // 2, W.accent)
    local name = shown.icon ~= nil and part.icons.name(shown.icon) or "All icons"
    list(x + marks.SIZE + GAP, HALF_W, name, shown.icons)
  elseif shown.listed then
    list((w - LIST_W) // 2, LIST_W, part.label, shown.parts)
  elseif shown.note ~= nil then
    draw.set(draw.windowText(parent, draw.FONTS.body, CENTRE, 0, 0, w, partheader.H), "content", shown.note)
  end

  local x = w
  for _, button in ipairs(shown.buttons) do
    local buttonW = labels.windowWidth(button.label, draw.POINTS.body) + BUTTON_PAD
    x = x - buttonW
    controls.button(parent, button.label, x, Y, buttonW, CONTROL_H, "dark", button.press)
    x = x - BUTTON_GAP
  end

  return function()
    if switch ~= nil then
      switch.show(part.enable.get())
    end
  end
end

return partheader
