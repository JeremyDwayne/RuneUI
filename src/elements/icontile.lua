-- An icon in its border over a background, as an aura row, a timer bar, a cooldown bar and the ammo icon draw one. A
-- debuff's has a dark line outside its border, so it stands out on any ground.
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local highlight = require("src/elements/highlight")
local style = require("src/settings/style")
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

-- Builds a tile's components on layer, unplaced: { layer, edge, band, background, icon, clip, frame }, band nil
-- unless debuffs says the tile can show one, and clip, a src/elements/zoomicon layer the icon can zoom in, nil without
-- clipped. edge and band fill the tile under the background, which leaves only their edges in sight.
function icontile.create(layer, debuffs, clipped)
  local tile = {
    layer = layer,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    band = debuffs and rect(layer, COLOURS.border, 0, 0, 0, 0) or nil,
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
  tile.all[#tile.all + 1] = tile.band
  -- The icon comes before the layer that holds it, as a tile destroyed goes in this order.
  tile.all[#tile.all + 1] = tile.clip
  return tile
end

-- How far border reaches out of an icon size pixels square, a debuff's when debuff is true, 0 for one inside it.
function icontile.reach(border, size, debuff)
  return border.outside and tileborder.drawn(border, size, debuff) or 0
end

-- Paints tile's border on its frame, with nothing behind the icon and lined with a dark line outside it. Painted again
-- only when one of them changes.
local function paintFrame(tile, border, width, out, lined)
  local frame = tile.frame
  pos(frame, tile.x - out, tile.y - out)
  local side, painted = tile.size + 2 * out, tile.painted
  if painted.border == border and painted.side == side and painted.lined == lined then
    return
  end
  painted.border, painted.side, painted.lined = border, side, lined
  draw.size(frame, side, side)
  frame:Clear()
  if border.rounded and width > 0 then
    boxborder.paint(frame, 0, 0, side, side, draw.rgba(border.colour), width - 1)
  elseif width > 0 then
    local line = lined and 1 or 0
    if lined then
      highlight.frame(frame, 0, 0, side, side, line, draw.opaque(COLOURS.border))
    end
    highlight.frame(frame, line, line, side - 2 * line, side - 2 * line, width - line, draw.rgba(border.colour))
  end
end

-- Shows tile at x, y in its layer, size pixels square, on background, a src/lib/colour or nil for the default, in
-- border, a src/settings/tileborder, and a debuff's when debuff is true.
-- left, top and side are then the box inside its border, where what draws over the icon goes, inset how far the icon
-- sits in from the tile's sides and out how far the border reaches past them, never on a tile with snug set, such as a
-- timer bar's, where the bar meets the icon.
function icontile.place(tile, x, y, size, background, border, debuff)
  background = background or tileicon.BACKGROUND
  local width = tileborder.drawn(border, size, debuff)
  local out = tile.snug and 0 or icontile.reach(border, size, debuff)
  local inset = width - out
  -- A rounded border has its own dark line. What draws over the icon starts a pixel into the border of one lined, which
  -- keeps the labels where every other icon has them.
  local lined = debuff == true and not border.rounded
  local inner = math.max(0, inset - (lined and 1 or 0))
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
  set(tile.edge, "rgb", lined and COLOURS.border or border.colour)
  pos(tile.edge, x - out, y - out)
  local reach = size + 2 * out
  draw.size(tile.edge, reach, reach)
  if tile.band ~= nil then
    set(tile.band, "hidden", not lined or framed or width == 0)
    set(tile.band, "rgb", border.colour)
    pos(tile.band, x - out + 1, y - out + 1)
    draw.size(tile.band, reach - 2, reach - 2)
  end
  set(tile.frame, "hidden", not framed)
  if framed then
    paintFrame(tile, border, width, out, lined)
  end
  local side = size - 2 * inset
  set(tile.background, "hidden", false)
  set(tile.background, "rgb", background)
  pos(tile.background, x + inset, y + inset)
  draw.size(tile.background, side, side)
  pos(tile.held, x + inset, y + inset)
  draw.size(tile.held, side, side)
end

-- How an icon in tint on background dims by shade, 0 to 1: the tint and the background it draws in, and how dark the
-- black drawn over both is. Over a see-through background those two darken in place of the black, nil then, which would
-- show as a square.
function icontile.dimmed(tint, background, shade)
  if colour.opacity(background) < 100 then
    return style.mix(tint, 0x000000, shade), style.mix(background, 0x000000, shade), nil
  end
  return tint, background, shade
end

-- The box a label on tile sits in, or one outside it sits round, as x, y and the length of a side: the tile, less what
-- its border takes past the first pixel, or with what it reaches out.
function icontile.labelBox(tile, outside)
  local by = outside and -tile.out or math.max(0, tile.left - tile.x - 1)
  return tile.x + by, tile.y + by, tile.size - 2 * by
end

return icontile
