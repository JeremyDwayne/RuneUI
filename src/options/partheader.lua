-- What is over a page's preview: the switch of the part shown at its left, the lists that pick the part and one of its
-- icons in the middle, and buttons for what can be done to it at its right. It is one line on a page of three columns
-- or more, and two on a narrower one where they do not fit that.
local controls = require("src/ui/controls")
local draw = require("src/ui/draw")
local grid = require("src/options/grid")
local marks = require("src/ui/marks")
local picklist = require("src/ui/picklist")

local partheader = {}

-- The height of a line.
partheader.H = 36
local W = draw.WINDOW
local LEFT, CENTRE = ui.AlignMode.TOPLEFT, ui.AlignMode.CENTRE
local LINE, H, CHECK, GAP = partheader.H, controls.H, controls.CHECK, grid.GAP

-- How many lines it takes on a page w wide for shown, as create takes it. The buttons are on the last, and the switch
-- goes with them under the lists of a page of two columns.
local function linesOf(w, shown)
  local columns, part, above = grid.columns(w), shown.part, shown.listed
  if columns == 1 then
    above = part.enable ~= nil or part.icons ~= nil or shown.note ~= nil
  end
  return columns < 3 and above and 2 or 1
end

-- How tall it is on a page w wide for shown, as create takes it.
function partheader.height(w, shown)
  return linesOf(w, shown) * LINE
end

-- Draws it on parent, w wide, for shown:
--
-- part, icon               the part shown, and the key of the icon of it whose settings show, or nil
-- listed                   whether there is a list to pick the part from
-- note                     optional, words in place of that list
-- parts(box), icons(box)   open the lists under box, { x, y, w, h } on parent
-- buttons                  { label, press } each, from the right
--
-- Returns a function that draws the switch as it is now.
function partheader.create(parent, w, shown)
  local part, switch, columns = shown.part, nil, grid.columns(w)
  local buttonsY = (linesOf(w, shown) - 1) * LINE
  if part.enable ~= nil and shown.icon == nil then
    local y = columns == 1 and 0 or buttonsY
    switch = controls.check(parent, GAP, y + (LINE - CHECK) // 2, part.enable.set)
    local label = draw.windowText(parent, draw.FONTS.body, LEFT, CHECK + 2 * GAP, y, 200, LINE)
    draw.set(label, "content", part.enable.label)
  end

  local function list(x, listW, name, open)
    local y = (LINE - H) // 2
    picklist.box(parent, x, y, listW, H, function()
      open({ x = x, y = y, w = listW, h = H })
    end)(name)
  end
  local iconName = part.icons ~= nil and (shown.icon ~= nil and part.icons.name(shown.icon) or "All icons") or nil
  if shown.listed then
    -- What the switch leaves at the left and the buttons at the right, for two lists with an arrow between them.
    local x, room = 0, w
    if columns > 2 then
      x, room = grid.STEP, (grid.controls(w) - 3) * grid.STEP - GAP
    end
    local listW = (room - 2 * GAP - marks.SIZE) // 2
    list(x, listW, part.label, shown.parts)
    if iconName ~= nil then
      x = x + listW + GAP
      marks.draw(parent, "right", x, (LINE - marks.SIZE) // 2, W.accent)
      list(x + marks.SIZE + GAP, listW, iconName, shown.icons)
    end
  elseif iconName ~= nil then
    list(grid.STEP, controls.W, iconName, shown.icons)
  elseif shown.note ~= nil then
    -- In the middle of the page, or beside the switch where the buttons would be over it there.
    local x, noteW = 0, w
    if columns < 3 then
      x, noteW = grid.STEP, controls.W
    end
    draw.set(draw.windowText(parent, draw.FONTS.body, CENTRE, x, 0, noteW, LINE), "content", shown.note)
  end
  controls.buttonLine(parent, w, buttonsY + (LINE - H) // 2, shown.buttons)

  return function()
    if switch ~= nil then
      switch.show(part.enable.get())
    end
  end
end

return partheader
