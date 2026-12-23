-- An icon in its border over a background, as an aura row, a timer bar, a cooldown bar and the ammo icon draw one. A
-- debuff's has a coloured ring between the two.
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local zoomicon = require("src/elements/zoomicon")

local icontile = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS

-- Builds the canvas tile's border is painted on where a rectangle under the background cannot show it, over every part
-- built so far.
function icontile.addFrame(tile)
  if tile.frame ~= nil then
    draw.drop(tile.frame)
  end
  tile.frame, tile.painted = draw.new(ui.Canvas, tile.layer), {}
  tile.all[1] = tile.frame
end

-- Builds a tile's components on layer, unplaced: { layer, edge, ring, background, icon, clip, frame }, ring nil without
-- ringed and clip, a src/elements/zoomicon layer the icon can zoom in, nil without clipped. edge and ring fill the tile
-- under the background, which leaves only their edges in sight.
function icontile.create(layer, ringed, clipped)
  local tile = {
    layer = layer,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    ring = ringed and rect(layer, COLOURS.border, 0, 0, 0, 0) or nil,
    background = rect(layer, tileicon.BACKGROUND, 0, 0, 0, 0),
  }
  if clipped then
    tile.clip, tile.icon = zoomicon.create(layer)
  else
    tile.icon = draw.new(ui.Sprite, layer)
  end
  -- What is placed over the background, whether the frame shows the border, and every component, for hiding the tile.
  tile.held, tile.framed = tile.clip or tile.icon, false
  tile.all = {}
  icontile.addFrame(tile)
  for _, part in ipairs({ tile.edge, tile.background, tile.icon }) do
    tile.all[#tile.all + 1] = part
  end
  tile.all[#tile.all + 1] = tile.ring
  -- The icon comes before the layer that holds it, as a tile destroyed goes in this order.
  tile.all[#tile.all + 1] = tile.clip
  return tile
end

-- How far border reaches out of an icon size pixels square, 0 for one inside it.
function icontile.reach(border, size)
  return border.outside and tileborder.drawn(border, size) or 0
end

-- Paints tile's border, and its debuff's ring or nil, on its frame, with nothing behind the icon. Painted again only
-- when one of them changes.
local function paintFrame(tile, border, width, out, ring)
  local frame = tile.frame
  pos(frame, tile.x - out, tile.y - out)
  local side, painted = tile.size + 2 * out, tile.painted
  if painted.border == border and painted.side == side and painted.ring == ring then
    return
  end
  painted.border, painted.side, painted.ring = border, side, ring
  draw.size(frame, side, side)
  frame:Clear()
  if border.rounded and width > 0 then
    boxborder.paint(frame, 0, 0, side, side, draw.rgba(border.colour), width - 1)
  elseif width > 0 then
    highlight.frame(frame, 0, 0, side, side, width, draw.rgba(border.colour))
  end
  if ring ~= nil then
    highlight.frame(frame, width, width, side - 2 * width, side - 2 * width, 1, draw.opaque(ring))
  end
end

-- Shows tile at x, y in its layer, size pixels square, on background, a src/lib/colour or nil for the default, in
-- border, a src/settings/tileborder, and inside that a ring of the colour ring, or nil for none.
-- left, top and side are then the box inside its border, where what draws over the icon goes, inset how far the icon
-- sits in from the tile's sides and out how far the border reaches past them, never on a tile with snug set, such as a
-- timer bar's, where the bar meets the icon.
function icontile.place(tile, x, y, size, background, border, ring)
  background = background or tileicon.BACKGROUND
  local width = tileborder.drawn(border, size)
  local out = tile.snug and 0 or icontile.reach(border, size)
  local inner = width - out
  local inset = inner + (ring and 1 or 0)
  tile.x, tile.y, tile.size, tile.inset, tile.out = x, y, size, inset, out
  tile.left, tile.top, tile.side = x + inner, y + inner, size - 2 * inner

  local clear = colour.opacity(background) < 100
  local framed = clear or border.rounded
  if framed ~= tile.framed then
    tile.framed = framed
    -- The edge takes the mouse for the tile's tooltip, which a hidden one would not.
    set(tile.edge, "alpha", framed and 0 or 1)
  end
  set(tile.edge, "hidden", false)
  set(tile.edge, "rgb", border.colour)
  pos(tile.edge, x - out, y - out)
  draw.size(tile.edge, size + 2 * out, size + 2 * out)
  if tile.ring ~= nil then
    set(tile.ring, "hidden", ring == nil or clear)
    set(tile.ring, "rgb", ring or COLOURS.border)
    pos(tile.ring, tile.left, tile.top)
    draw.size(tile.ring, tile.side, tile.side)
  end
  set(tile.frame, "hidden", not framed)
  if framed then
    paintFrame(tile, border, width, out, clear and ring or nil)
  end
  local side = size - 2 * inset
  set(tile.background, "hidden", false)
  set(tile.background, "rgb", background)
  pos(tile.background, x + inset, y + inset)
  draw.size(tile.background, side, side)
  pos(tile.held, x + inset, y + inset)
  draw.size(tile.held, side, side)
end

-- The box a label on tile sits in, or one outside it sits round, as x, y and the length of a side: the tile, less what
-- its border takes past the first pixel, or with what it reaches out.
function icontile.labelBox(tile, outside)
  local by = outside and -tile.out or math.max(0, tile.left - tile.x - 1)
  return tile.x + by, tile.y + by, tile.size - 2 * by
end

return icontile
