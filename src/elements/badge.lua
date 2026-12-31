-- A character or two on an icon in a box of their own, so they read over any art: the number that says in what order a
-- boss's icon came, and Auto Revolution's letter. Text and box go inside the icon or outside it together. style gives
-- what show draws by, once for each look.
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local hudparts = require("src/elements/hudparts")
local icontile = require("src/elements/icontile")
local labels = require("src/settings/labels")
local paint = require("src/ui/paint")
local tileborder = require("src/settings/tileborder")

local badge = {}

local set = draw.set

-- How the badges on layer draw by setting, their src/settings/labels one, in look, a src/settings/style look:
-- { text, dark, background, border, edge, side }. text is their hudparts.resolve, dark whether the background wants
-- Auto's dark text, edge how many pixels wide the border draws and side the box's, which grows with that. box is
-- { background, border, room, rgb }: room how much taller than its text the box is inside its border, and rgb the
-- colour of a text with none of its own, nil for the look's.
function badge.style(layer, look, setting, box)
  local text, edge = hudparts.resolve(setting, look, "small"), tileborder.drawn(box.border)
  text.rgb = text.rgb or box.rgb
  return {
    text = text,
    dark = text.rgb == nil and look.auto and colour.opacity(box.background) > 50 and colour.dark(box.background),
    background = box.background,
    border = box.border,
    edge = edge,
    side = hudparts.whole(layer, text.points + box.room) + draw.px(layer, 2 * edge),
  }
end

local function newBox(layer)
  return draw.new(ui.Canvas, layer)
end

local function paintBox(box, by)
  if not draw.stale(box, by.side, by.background, by.border) then
    return
  end
  local side, inset = by.side, draw.px(box, by.edge)
  draw.size(box, side, side)
  box:Clear()
  paint.rect(box, inset, inset, side - 2 * inset, side - 2 * inset, draw.rgba(by.background))
  boxborder.paint(box, 0, 0, side, side, by.border, by.edge)
end

-- Where the box goes on the placed tile, or round it on its element's draw.float, on whole pixels.
local function corner(tile, by)
  local text, side = by.text, by.side
  local left, top, size = icontile.labelBox(tile, text.outside)
  if text.outside then
    local x, y, w, _, column = labels.outside(text.setting, side, left + draw.FLOAT.x, top + draw.FLOAT.y, size, size)
    return x + draw.trim(tile.layer, (w - side) * column / 2), y
  end
  local across = draw.trim(tile.layer, (size - side) * ((text.place - 1) % 3) / 2)
  local down = draw.trim(tile.layer, (size - side) * ((text.place - 1) // 3) / 2)
  return left + across + text.setting.x, top + down + text.setting.y
end

-- Shows content, nil for none, as badge key of the placed tile by by, a badge.style of look.
function badge.show(tile, key, content, by, look)
  local text = by.text
  local shows = content ~= nil and text.on
  if not shows and tile[key] == nil then
    return
  end
  local box = icontile.part(tile, key .. "Box", text.outside, newBox)
  local label = icontile.label(tile, key, text.outside)
  local x, y = corner(tile, by)
  paintBox(box, by)
  draw.pos(box, x, y)
  set(box, "hidden", not shows)
  draw.pos(label, x, y)
  draw.size(label, by.side, by.side)
  set(label, "hidden", not shows)
  set(label, "content", content and tostring(content) or "")
  hudparts.styleFont(label, text.font, look, by.dark, text.rgb)
end

return badge
