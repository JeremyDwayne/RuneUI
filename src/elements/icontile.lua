-- An icon in its border over a background, as a buff row, a timer bar, a cooldown bar and the ammo icon draw one. A
-- debuff's has a dark line outside its border, so it stands out on any ground.
local boxborder = require("src/elements/boxborder")
local colour = require("src/lib/colour")
local draw = require("src/ui/draw")
local labels = require("src/settings/labels")
local paint = require("src/ui/paint")
local style = require("src/settings/style")
local tileborder = require("src/settings/tileborder")
local tileicon = require("src/settings/tileicon")
local zoomicon = require("src/elements/zoomicon")

local icontile = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS

-- Builds a tile's components on layer, unplaced: { layer, edge, band, background, ringEdge, ring, icon, clip, frame },
-- band nil unless debuffs says the tile can show one, ringEdge and ring, sprites between the background and the icon,
-- nil without ringed, and clip, a src/elements/zoomicon layer the icon can zoom in, nil without clipped. edge and band
-- fill the tile under the background, which leaves only their edges in sight, and frame is the canvas the border is
-- painted on where they cannot show it. element is the element's own layer, where layer is one on it.
function icontile.create(layer, debuffs, clipped, element, ringed)
  local tile = {
    layer = layer,
    element = element or layer,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    band = debuffs and rect(layer, COLOURS.border, 0, 0, 0, 0) or nil,
    background = rect(layer, tileicon.BACKGROUND, 0, 0, 0, 0),
    ringEdge = ringed and draw.new(ui.Sprite, layer) or nil,
    ring = ringed and draw.new(ui.Sprite, layer) or nil,
  }
  if clipped then
    tile.clip, tile.icon = zoomicon.create(layer)
  else
    tile.icon = draw.new(ui.Sprite, layer)
  end
  -- What is placed over the background, and whether the frame shows the border.
  tile.picture, tile.framed = tile.clip or tile.icon, false
  tile.frame = draw.new(ui.Canvas, layer)
  -- Every component, for hiding the tile: these, and each built on it later. The icon comes before the layer that holds
  -- it, as a tile destroyed goes in this order.
  tile.all = { tile.frame, tile.edge, tile.background, tile.icon }
  tile.all[#tile.all + 1] = tile.band
  tile.all[#tile.all + 1] = tile.ringEdge
  tile.all[#tile.all + 1] = tile.ring
  tile.all[#tile.all + 1] = tile.clip
  -- Each icontile.part built so far, by key: those on the icon, and those outside it. Then the layer of each on the
  -- icon that goes on another than the tile's.
  tile.inside, tile.outside, tile.labelLayers = {}, {}, {}
  return tile
end

-- Adds part to those that hide with tile, and returns it.
function icontile.add(tile, part)
  tile.all[#tile.all + 1] = part
  return part
end

-- Hides tile with all that draws on it, and ends its flash.
function icontile.hide(tile)
  draw.hideAll(tile.all, true)
  tile.flashLeft = nil
end

-- How wide border draws on an icon on layer, size square, a debuff's when debuff is true.
function icontile.borderWidth(layer, border, size, debuff)
  return draw.px(layer, tileborder.drawn(border, draw.pixels(layer, size), debuff))
end

-- How far border reaches out of an icon on layer, size square, a debuff's when debuff is true, 0 for one inside it.
function icontile.reach(layer, border, size, debuff)
  return border.outside and icontile.borderWidth(layer, border, size, debuff) or 0
end

-- Paints tile's border on its frame, width with a dark line outside it when lined, and with nothing behind the icon.
-- Painted again only when one of them changes.
local function paintFrame(tile, border, width, out, lined)
  local frame = tile.frame
  pos(frame, tile.x - out, tile.y - out)
  local side = tile.size + 2 * out
  if not draw.stale(frame, border, side, lined) then
    return
  end
  draw.size(frame, side, side)
  frame:Clear()
  local line = lined and width > 0 and draw.px(frame, 1) or 0
  if line > 0 then
    paint.frame(frame, 0, 0, side, side, 1, draw.opaque(COLOURS.border))
  end
  boxborder.paint(frame, line, line, side - 2 * line, side - 2 * line, border, draw.pixels(frame, width - line))
end

-- Shows tile at x, y in its layer, size square, on background, a src/lib/colour or nil for the default, in
-- border, a src/settings/tileborder, and a debuff's when debuff is true.
-- left, top and side are then the box inside its border, where what draws over the icon goes, inset how far the icon
-- sits in from the tile's sides and out how far the border reaches past them, never on a tile with snug set, such as a
-- timer bar's, where the bar meets the icon. The icon leaves as much of the background as the tile's gap says, or none.
function icontile.place(tile, x, y, size, background, border, debuff)
  background = background or tileicon.BACKGROUND
  local layer, pixel = tile.layer, draw.px(tile.layer, 1)
  x, y = draw.snap(layer, x, y, 0, 0)
  size = draw.trim(layer, size)
  local width = icontile.borderWidth(layer, border, size, debuff)
  local out = tile.snug and 0 or icontile.reach(layer, border, size, debuff)
  local inset = width - out
  -- A rounded border has its own dark line. What draws over the icon starts a pixel into the border of one lined, which
  -- keeps the labels where every other icon has them.
  local lined = debuff == true and not border.rounded
  local inner = math.max(0, inset - (lined and pixel or 0))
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
    pos(tile.band, x - out + pixel, y - out + pixel)
    draw.size(tile.band, reach - 2 * pixel, reach - 2 * pixel)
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
  local gap = tile.gap or 0
  pos(tile.picture, x + inset + gap, y + inset + gap)
  draw.size(tile.picture, side - 2 * gap, side - 2 * gap)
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
  local by = outside and -tile.out or math.max(0, tile.left - tile.x - draw.px(tile.layer, 1))
  return tile.x + by, tile.y + by, tile.size - 2 * by
end

-- A label of tile's on layer. It takes an outline, unless edged is false on a tile whose icons need none.
local function buildLabel(layer, tile, key)
  local plain = tile.edged == false and key ~= "buffTime"
  local new = plain and draw.text or draw.edgedText
  return new(layer, draw.FONTS.small, ui.AlignMode.CENTRE, 0, 0, 0, 0)
end

-- The part key of tile, which tile[key] then is: on its layer in tile.labelLayers or else the tile's own, or while
-- outside is true on its element's draw.float, as those clip. build(layer, tile, key) builds each on its first use, and
-- the other one hides.
function icontile.part(tile, key, outside, build)
  local here, there = tile.inside, tile.outside
  if outside then
    here, there = there, here
  end
  if here[key] == nil then
    local layer = outside and draw.float(tile.element) or tile.labelLayers[key] or tile.layer
    here[key] = icontile.add(tile, build(layer, tile, key))
  end
  if there[key] ~= nil then
    set(there[key], "hidden", true)
  end
  tile[key] = here[key]
  return here[key]
end

-- The icontile.part that shows tile's label key.
function icontile.label(tile, key, outside)
  return icontile.part(tile, key, outside, buildLabel)
end

-- Places tile's label key by r, its src/elements/hudparts resolve with the spot, and any grow, labels.place takes, and
-- down pixels lower, nil for none. Returns the label.
function icontile.placeLabel(tile, key, r, down)
  local label = icontile.label(tile, key, r.outside)
  local left, top, side = icontile.labelBox(tile, r.outside)
  local grow = r.grow or 0
  local x, y, w, h, column
  if r.outside then
    local tall = r.spot.h + math.max(0, grow)
    x, y, w, h, column = labels.outside(r.setting, tall, left + draw.FLOAT.x, top + draw.FLOAT.y, side, side)
  else
    x, y, w, h, column = labels.place(r.setting, r.spot, left, top, side, side, grow)
  end
  pos(label, x, y + (down or 0))
  draw.size(label, w, h)
  draw.align(label, draw.COLUMNS[column])
  return label
end

return icontile
