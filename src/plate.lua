-- One nameplate: a name over an optional health bar, placed by the bottom centre of what it shows. The bar's
-- components are built the first time the plate shows a fill, so a plate that only names costs one component.
local plate = {}

local draw = require("src/draw")
local style = require("src/style")

local set = draw.set
local pos = draw.pos
local size = draw.size

-- The name's box, wide and tall enough for a long name in the largest text size, its text on the bottom edge.
plate.NAME_W = 200
plate.NAME_H = 24
-- The bar's size, and its size while it holds the exact lifepoints.
plate.BAR = { w = 60, h = 5 }
plate.TEXT_BAR = { w = 80, h = 12 }
-- Space between the name and the bar's edge.
local GAP = 1

-- A hidden plate on parent. Returns { setLook(plates), show(name, rgb, fill, text), place(x, y), hide() }:
-- setLook takes a src/style look's plates, show a name in rgb with fill from 0 to 1 and the lifepoints text, or
-- nil for either to leave the bar off, and place puts the plate's bottom centre at x, y. Every write skips an
-- unchanged value.
function plate.create(parent)
  local p = {}
  local look = nil
  local label = draw.new(ui.Text, parent)
  label:AlignTo(ui.AlignMode.CENTRE, ui.AlignMode.BOTTOMRIGHT)
  size(label, plate.NAME_W, plate.NAME_H)
  set(label, "hidden", true)
  local bar = nil
  local fill = nil
  local text = nil
  local rgb = nil

  local function buildBar()
    local box = plate.TEXT_BAR
    bar = {
      edge = draw.rect(parent, 0, 0, 0, 0, 0),
      empty = draw.rect(parent, 0, 0, 0, 0, 0),
      fill = draw.rect(parent, 0, 0, 0, 0, 0),
      value = draw.text(parent, id.Font.NOTOSANS_BOLD_10, ui.AlignMode.CENTRE, 0, 0, box.w, box.h),
    }
  end

  local function barSize()
    return look ~= nil and look.lifepoints and plate.TEXT_BAR or plate.BAR
  end

  local function styleAll()
    if look == nil then
      return
    end
    local native = look.outline and style.outlineFont(look.font)
    set(label, "font", id.Font[native or look.font])
    set(label, "isShadowed", look.shadow or (look.outline and not native))
    set(label, "rgb", rgb or look.name)
    if bar == nil then
      return
    end
    local dims = barSize()
    set(bar.edge, "hidden", fill == nil or look.edge == nil)
    set(bar.edge, "rgb", look.edge or 0)
    size(bar.edge, dims.w + 2, dims.h + 2)
    set(bar.empty, "hidden", fill == nil)
    set(bar.empty, "rgb", look.empty)
    size(bar.empty, dims.w, dims.h)
    set(bar.fill, "hidden", fill == nil)
    set(bar.fill, "rgb", look.health)
    size(bar.fill, math.floor(dims.w * (fill or 0) + 0.5), dims.h)
    set(bar.value, "hidden", fill == nil or not look.lifepoints or text == nil)
    set(bar.value, "content", text or "")
  end

  function p.setLook(plates)
    look = plates
    styleAll()
  end

  function p.show(name, nameRgb, newFill, newText)
    set(label, "hidden", false)
    set(label, "content", name)
    rgb = nameRgb
    fill = newFill
    text = newText
    if fill ~= nil and bar == nil then
      buildBar()
    end
    styleAll()
  end

  function p.place(x, y)
    if fill == nil then
      pos(label, x - plate.NAME_W // 2, y - plate.NAME_H)
      return
    end
    local dims = barSize()
    local left = x - dims.w // 2
    local top = y - dims.h - 1
    pos(bar.edge, left - 1, top - 1)
    pos(bar.empty, left, top)
    pos(bar.fill, left, top)
    pos(bar.value, x - plate.TEXT_BAR.w // 2, top + (dims.h - plate.TEXT_BAR.h) // 2)
    pos(label, x - plate.NAME_W // 2, top - 1 - GAP - plate.NAME_H)
  end

  function p.hide()
    set(label, "hidden", true)
    if bar ~= nil then
      draw.hideAll({ bar.edge, bar.empty, bar.fill, bar.value }, true)
    end
  end

  return p
end

return plate
