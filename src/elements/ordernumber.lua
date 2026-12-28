-- The number on a boss's icon that says in what order it came. It has a box of its own, so it reads over any art, and
-- the two go inside the icon or outside it together. style gives what show draws by, once for each look.
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local paint = require("src/ui/paint")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")

local ordernumber = {}

local set = draw.set

-- How the numbers on the icons of the boss frame on layer draw in look, a src/settings/style look:
-- { text, dark, background, border, edge, side, spill }. text is their hudparts.resolve, dark whether the background
-- wants Auto's dark text, edge how many pixels wide the border draws, side the box's, which grows with that, and spill
-- how far past an icon a box inside it reaches.
function ordernumber.style(layer, look)
  local boss, text = look.frames.boss, hudparts.resolve(look.labels.bossOrder, look, "small")
  local background, border = boss.orderBackground, boss.orderBorder
  local edge = tileborder.drawn(border)
  local side = draw.px(layer, math.ceil(draw.pixels(layer, text.points + 1)) + 2 * edge)
  return {
    text = text,
    dark = text.rgb == nil and look.auto and colour.opacity(background) > 50 and style.dark(background),
    background = background,
    border = border,
    edge = edge,
    side = side,
    spill = text.on and not text.outside and math.max(0, side - boss.icon) or 0,
  }
end

local function newBox(layer)
  return draw.new(ui.Canvas, layer)
end

local function paintBox(box, order)
  if not draw.stale(box, order.side, order.background, order.border) then
    return
  end
  local side, inset = order.side, draw.px(box, order.edge)
  draw.size(box, side, side)
  box:Clear()
  paint.rect(box, inset, inset, side - 2 * inset, side - 2 * inset, draw.rgba(order.background))
  boxborder.paint(box, 0, 0, side, side, order.border, order.edge)
end

-- Where the box goes on the placed tile, or round it on its element's draw.float.
local function corner(tile, order)
  local text, side = order.text, order.side
  local left, top, size = icontile.labelBox(tile, text.outside)
  if text.outside then
    local x, y, w, _, column = labels.outside(text.setting, side, left + draw.FLOAT.x, top + draw.FLOAT.y, size, size)
    return x + (w - side) * column / 2, y
  end
  local across, down = (text.place - 1) % 3 / 2, (text.place - 1) // 3 / 2
  return left + (size - side) * across + text.setting.x, top + (size - side) * down + text.setting.y
end

-- Shows number, nil for none, on the placed tile by order, an ordernumber.style of look.
function ordernumber.show(tile, number, order, look)
  local text = order.text
  local shows = number ~= nil and text.on
  if not shows and tile.order == nil then
    return
  end
  local box = icontile.part(tile, "orderBox", text.outside, newBox)
  local label = icontile.label(tile, "order", text.outside)
  local x, y = corner(tile, order)
  paintBox(box, order)
  draw.pos(box, x, y)
  set(box, "hidden", not shows)
  draw.pos(label, x, y)
  draw.size(label, order.side, order.side)
  draw.align(label, ui.AlignMode.CENTRE)
  set(label, "hidden", not shows)
  set(label, "content", number and tostring(number) or "")
  hudparts.styleFont(label, text.font, look, order.dark, text.rgb)
end

return ordernumber
