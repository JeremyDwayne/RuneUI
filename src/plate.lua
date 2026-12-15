-- One nameplate: a name in the nameplate look, placed by the bottom centre of its text.
local plate = {}

local draw = require("src/draw")
local style = require("src/style")

local set = draw.set

-- The name's box, wide and tall enough for a long name in the largest text size, its text on the bottom edge.
plate.W = 200
plate.H = 24

-- A hidden plate on parent. Returns { setLook(plates), show(name, rgb, addSize), place(x, y), hide() }: setLook
-- takes a src/style look's plates, show a name in rgb, or the look's name colour for nil, at a boss's adds' size
-- when addSize is set, and place puts the name's bottom centre at x, y. Every write skips an unchanged value.
function plate.create(parent)
  local p = {}
  local look = nil
  local rgb = nil
  local small = false
  local label = draw.new(ui.Text, parent)
  label:AlignTo(ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT)
  draw.size(label, plate.W, plate.H)
  set(label, "hidden", true)

  local function restyle()
    if look == nil then
      return
    end
    local font = small and look.addFont or look.font
    local native = look.outline and style.outlineFont(font)
    set(label, "font", id.Font[native or font])
    set(label, "isShadowed", look.shadow or (look.outline and not native))
    set(label, "rgb", rgb or look.name)
  end

  function p.setLook(plates)
    look = plates
    restyle()
  end

  function p.show(name, nameRgb, addSize)
    set(label, "hidden", false)
    set(label, "content", name)
    rgb, small = nameRgb, addSize
    restyle()
  end

  function p.place(x, y)
    draw.pos(label, x - plate.W // 2, y - plate.H)
  end

  function p.hide()
    set(label, "hidden", true)
  end

  return p
end

return plate
