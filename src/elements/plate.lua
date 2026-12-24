-- One nameplate: a name in the nameplate look, placed by the bottom centre of its text.
local plate = {}

local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local style = require("src/settings/style")

local set = draw.set

-- The name's box, wide and tall enough for a long name in the largest text size, its text on the bottom edge.
plate.W = 480
local H = 60

-- A hidden plate on parent. Returns { show(name, look, rgb, scale), place(x, y), hide() }: show draws name as look, a
-- kind of name in a src/settings/style look's plates, in rgb, or the look's own colour for nil, at scale times its text
-- size, and place puts the name's bottom centre at x, y. Every write skips an unchanged value.
function plate.create(parent)
  local p = {}
  local label = draw.new(ui.Text, parent)
  label:AlignTo(ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT)
  draw.size(label, plate.W, H)
  set(label, "hidden", true)

  function p.show(name, look, rgb, scale)
    set(label, "hidden", false)
    set(label, "content", name)
    hudparts.styleFont(label, style.plateFont(look, scale), look, false, rgb or look.rgb)
  end

  function p.place(x, y)
    draw.pos(label, x - plate.W // 2, y - H)
  end

  function p.hide()
    set(label, "hidden", true)
  end

  return p
end

return plate
