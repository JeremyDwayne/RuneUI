-- An icon in a black edge over a background, as an aura row, a timer bar and the ammo icon draw one. A debuff's has a
-- coloured ring between the two.
local draw = require("src/ui/draw")
local tileicon = require("src/settings/tileicon")

local icontile = {}

local set = draw.set
local pos = draw.pos
local rect = draw.rect
local COLOURS = draw.COLOURS

-- Builds a tile's components on layer, unplaced: { layer, edge, ring, background, icon }, ring nil without ringed.
function icontile.create(layer, ringed)
  return {
    layer = layer,
    edge = rect(layer, COLOURS.border, 0, 0, 0, 0),
    ring = ringed and rect(layer, COLOURS.border, 0, 0, 0, 0) or nil,
    background = rect(layer, tileicon.BACKGROUND, 0, 0, 0, 0),
    icon = draw.new(ui.Sprite, layer),
  }
end

-- Puts tile at x, y in its layer, size pixels square, its icon inside a ring of the colour ring, or nil for none.
function icontile.place(tile, x, y, size, ring)
  local inset = ring and 2 or 1
  local side = size - 2 * inset
  tile.x, tile.y, tile.size, tile.inset = x, y, size, inset
  pos(tile.edge, x, y)
  draw.size(tile.edge, size, size)
  if tile.ring ~= nil then
    set(tile.ring, "hidden", ring == nil)
    set(tile.ring, "rgb", ring or COLOURS.border)
    pos(tile.ring, x + 1, y + 1)
    draw.size(tile.ring, size - 2, size - 2)
  end
  pos(tile.background, x + inset, y + inset)
  draw.size(tile.background, side, side)
  pos(tile.icon, x + inset, y + inset)
  draw.size(tile.icon, side, side)
end

return icontile
