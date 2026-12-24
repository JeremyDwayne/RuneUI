-- The line over a page's preview: the switch of the part shown at its left, the lists that pick the part and one of its
-- icons in the middle, and buttons for what can be done to it at its right.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local marks = require("src/ui/marks")
local picklist = require("src/ui/picklist")

local partheader = {}

partheader.H = 36
local W = draw.WINDOW
local LEFT, CENTRE = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE
local H, CHECK, GAP = controls.H, controls.CHECK, 8
local Y = (partheader.H - H) // 2
-- Where the part list starts, a control in from the left, and how wide it and the icon list are, which take up three
-- controls with the arrow between them.
local LIST_X = grid.STEP
local LIST_W = (3 * grid.STEP - grid.GAP - marks.SIZE - 2 * GAP) // 2

-- Draws the line on parent, a page wide, for shown:
--
-- part, icon               the part shown, and the key of the icon of it whose settings show, or nil
-- listed                   whether there is a list to pick the part from
-- note                     optional, words in place of that list
-- parts(box), icons(box)   open the lists under box, { x, y, w, h } on parent
-- buttons                  { label, press } each, from the right
--
-- Returns a function that draws the switch as it is now.
function partheader.create(parent, shown)
  local part, switch = shown.part, nil
  if part.enable ~= nil and shown.icon == nil then
    switch = controls.check(parent, 0, (partheader.H - CHECK) // 2, part.enable.set)
    local label = draw.windowText(parent, draw.FONTS.body, LEFT, CHECK + GAP, 0, 200, partheader.H)
    draw.set(label, "content", part.enable.label)
  end

  local function list(x, name, open)
    picklist.box(parent, x, Y, LIST_W, H, function()
      open({ x = x, y = Y, w = LIST_W, h = H })
    end)(name)
  end
  if shown.listed then
    list(LIST_X, part.label, shown.parts)
    if part.icons ~= nil then
      local x = LIST_X + LIST_W + GAP
      marks.draw(parent, "right", x, (partheader.H - marks.SIZE) // 2, W.accent)
      local name = shown.icon ~= nil and part.icons.name(shown.icon) or "All icons"
      list(x + marks.SIZE + GAP, name, shown.icons)
    end
  elseif shown.note ~= nil then
    draw.set(draw.windowText(parent, draw.FONTS.body, CENTRE, 0, 0, grid.W, partheader.H), "content", shown.note)
  end
  controls.buttonLine(parent, grid.W, Y, shown.buttons)

  return function()
    if switch ~= nil then
      switch.show(part.enable.get())
    end
  end
end

return partheader
